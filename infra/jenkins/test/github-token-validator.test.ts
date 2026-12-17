import { spawnSync } from "node:child_process";
import {
  chmodSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";

const validatorPath = resolve(
  __dirname,
  "../scripts/validate-github-token.sh",
);

function runValidator(token: string, status: number) {
  const tempDir = mkdtempSync(join(tmpdir(), "github-token-gate-"));
  const curlPath = join(tempDir, "curl");
  const argsPath = join(tempDir, "curl-args");
  const stdinPath = join(tempDir, "curl-stdin");
  writeFileSync(
    curlPath,
    [
      "#!/usr/bin/env bash",
      "printf '%s\\n' \"$*\" > \"$MOCK_CURL_ARGS\"",
      'cat > "$MOCK_CURL_STDIN"',
      "printf '%s' \"$MOCK_HTTP_STATUS\"",
      "",
    ].join("\n"),
  );
  chmodSync(curlPath, 0o700);

  try {
    const result = spawnSync("bash", [validatorPath], {
      encoding: "utf8",
      input: token,
      env: {
        ...process.env,
        PATH: `${tempDir}:${process.env.PATH ?? ""}`,
        MOCK_CURL_ARGS: argsPath,
        MOCK_CURL_STDIN: stdinPath,
        MOCK_HTTP_STATUS: String(status),
      },
    });
    const curlArgs = readFileSync(argsPath, "utf8");
    const curlStdin = readFileSync(stdinPath, "utf8");
    return { result, curlArgs, curlStdin };
  } finally {
    rmSync(tempDir, { recursive: true, force: true });
  }
}

test("only HTTP 200 is accepted and the token is not a curl argument", () => {
  for (const status of [401, 403]) {
    const { result, curlArgs, curlStdin } = runValidator("mock-token", status);
    expect(result.status).not.toBe(0);
    expect(curlArgs).toContain("--header @-");
    expect(curlArgs).not.toContain("mock-token");
    expect(curlStdin).toContain("Authorization: Bearer mock-token");
  }

  const { result, curlArgs, curlStdin } = runValidator("mock-token", 200);
  expect(result.status).toBe(0);
  expect(curlArgs).toContain("https://api.github.com/repos/ch-arslanahmad/recruitly");
  expect(curlArgs).not.toContain("mock-token");
  expect(curlStdin).toContain("Authorization: Bearer mock-token");
});

test("placeholder value is rejected before making an HTTP request", () => {
  const tempDir = mkdtempSync(join(tmpdir(), "github-token-placeholder-"));
  const curlPath = join(tempDir, "curl");
  writeFileSync(curlPath, "#!/usr/bin/env bash\nexit 99\n");
  chmodSync(curlPath, 0o700);

  try {
    const result = spawnSync("bash", [validatorPath], {
      encoding: "utf8",
      input: "dummy-placeholder-token",
      env: { ...process.env, PATH: `${tempDir}:${process.env.PATH ?? ""}` },
    });
    expect(result.status).not.toBe(0);
  } finally {
    rmSync(tempDir, { recursive: true, force: true });
  }
});
