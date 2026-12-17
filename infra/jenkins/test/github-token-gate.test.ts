import { assertGithubTokenIsValid } from "../lib/github-token-gate";

const gateError =
  'GitHub token gate failed: Secrets Manager secret "github-token" is missing, empty, a placeholder, or invalid for ch-arslanahmad/recruitly. ' +
  "Run: bash infra/jenkins/scripts/manage-jenkins-access.sh store-github-token";

function makeRunner(token: string, validatorFails = false) {
  const calls: Array<{
    command: string;
    args: string[];
    options: { encoding: "utf8"; input?: string };
  }> = [];

  const run = (
    command: string,
    args: string[],
    options: { encoding: "utf8"; input?: string },
  ): string => {
    calls.push({ command, args, options });
    if (command === "aws") {
      if (!token) {
        throw new Error("secret not found");
      }
      return `${token}\n`;
    }
    if (validatorFails) {
      throw new Error("GitHub returned a non-200 response");
    }
    return "";
  };

  return { run, calls };
}

test("missing secret stops with recovery command", () => {
  const { run } = makeRunner("");
  expect(() => assertGithubTokenIsValid(run)).toThrow(gateError);
});

test("placeholder secret is rejected by the shared validator", () => {
  const { run, calls } = makeRunner("placeholder-token", true);
  expect(() => assertGithubTokenIsValid(run)).toThrow(gateError);
  expect(calls[1].command).toBe("bash");
  expect(calls[1].options.input).toBe("placeholder-token");
});

test.each([401, 403])("GitHub HTTP %s stops synth/deploy", (status) => {
  const { run } = makeRunner(`token-rejected-${status}`, true);
  expect(() => assertGithubTokenIsValid(run)).toThrow(gateError);
});

test("valid token is fetched through AWS stdin/output and passed to validator on stdin", () => {
  const token = "mock-valid-token";
  const { run, calls } = makeRunner(token);
  expect(() => assertGithubTokenIsValid(run)).not.toThrow();
  expect(calls[0].command).toBe("aws");
  expect(calls[0].args).toContain("get-secret-value");
  expect(calls[0].args).not.toContain(token);
  expect(calls[1].command).toBe("bash");
  expect(calls[1].args[0]).toMatch(/validate-github-token\.sh$/);
  expect(calls[1].options.input).toBe(token);
});
