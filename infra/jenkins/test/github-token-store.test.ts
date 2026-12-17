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

const scriptsDir = resolve(__dirname, "../scripts");
const storeScript = join(scriptsDir, "manage-jenkins-access.sh");

function setupMocks(httpStatus: number) {
  const tempDir = mkdtempSync(join(tmpdir(), "github-token-store-"));
  const awsPath = join(tempDir, "aws");
  const curlPath = join(tempDir, "curl");
  const callsPath = join(tempDir, "calls");
  const secretPath = join(tempDir, "secret");
  writeFileSync(callsPath, "");

  writeFileSync(
    curlPath,
    [
      "#!/usr/bin/env bash",
      "cat >/dev/null",
      "printf '%s' \"$MOCK_HTTP_STATUS\"",
      "",
    ].join("\n"),
  );
  writeFileSync(
    awsPath,
    [
      "#!/usr/bin/env bash",
      "set -Eeuo pipefail",
      "printf '%s\\n' \"$*\" >> \"$MOCK_AWS_CALLS\"",
      'if [[ "$1 $2" == "secretsmanager describe-secret" ]]; then exit 1; fi',
      'if [[ "$1 $2" == "secretsmanager create-secret" ]]; then',
      '  for arg in "$@"; do',
      '    if [[ "$arg" == file://* ]]; then cat "${arg#file://}" > "$MOCK_SECRET"; fi',
      "  done",
      "  exit 0",
      "fi",
      'if [[ "$1 $2" == "secretsmanager get-secret-value" ]]; then cat "$MOCK_SECRET"; exit 0; fi',
      "exit 2",
      "",
    ].join("\n"),
  );
  chmodSync(curlPath, 0o700);
  chmodSync(awsPath, 0o700);

  return {
    tempDir,
    callsPath,
    secretPath,
    env: {
      ...process.env,
      PATH: `${tempDir}:${process.env.PATH ?? ""}`,
      MOCK_HTTP_STATUS: String(httpStatus),
      MOCK_AWS_CALLS: callsPath,
      MOCK_SECRET: secretPath,
      AWS_REGION: "us-east-1",
    },
  };
}

test("invalid token exits before any Secrets Manager write", () => {
  const mocks = setupMocks(403);
  const token = "candidate-token";
  try {
    const result = spawnSync("bash", [storeScript, "store-github-token"], {
      encoding: "utf8",
      input: `${token}\n`,
      env: mocks.env,
    });
    expect(result.status).not.toBe(0);
    expect(result.stdout).toContain("No value was changed");
    expect(readFileSync(mocks.callsPath, "utf8")).toBe("");
    expect(result.stdout).not.toContain(token);
    expect(result.stderr).not.toContain(token);
  } finally {
    rmSync(mocks.tempDir, { recursive: true, force: true });
  }
});

test("valid token creates the external secret and verifies read-back", () => {
  const mocks = setupMocks(200);
  const token = "candidate-token";
  try {
    const result = spawnSync("bash", [storeScript, "store-github-token"], {
      encoding: "utf8",
      input: `${token}\n`,
      env: mocks.env,
    });
    expect(result.status).toBe(0);
    expect(result.stdout).toContain("stored and verified.");
    expect(readFileSync(mocks.secretPath, "utf8")).toBe(token);
    const awsCalls = readFileSync(mocks.callsPath, "utf8");
    expect(awsCalls).toContain("create-secret");
    expect(awsCalls).toContain("get-secret-value");
    expect(awsCalls).not.toContain(token);
    expect(result.stdout).not.toContain(token);
    expect(result.stderr).not.toContain(token);
  } finally {
    rmSync(mocks.tempDir, { recursive: true, force: true });
  }
});
