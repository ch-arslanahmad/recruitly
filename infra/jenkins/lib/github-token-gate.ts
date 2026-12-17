import { execFileSync } from "node:child_process";
import { resolve } from "node:path";

const secretName = "github-token";
const region = "us-east-1";
const validationError =
  `GitHub token gate failed: Secrets Manager secret "${secretName}" is missing, empty, a placeholder, or invalid for ch-arslanahmad/recruitly. ` +
  "Run: bash infra/jenkins/scripts/manage-jenkins-access.sh store-github-token";

interface CommandOptions {
  encoding: "utf8";
  input?: string;
}

type CommandRunner = (
  command: string,
  args: string[],
  options: CommandOptions,
) => string;

function runCommand(
  command: string,
  args: string[],
  options: CommandOptions,
): string {
  return execFileSync(command, args, options);
}

export function assertGithubTokenIsValid(
  run: CommandRunner = runCommand,
): void {
  try {
    const tokenOutput = run(
      "aws",
      [
        "secretsmanager",
        "get-secret-value",
        "--secret-id",
        secretName,
        "--region",
        region,
        "--query",
        "SecretString",
        "--output",
        "text",
      ],
      { encoding: "utf8" },
    );
    const token = tokenOutput.replace(/\r?\n$/, "");
    const validatorPath = resolve(
      __dirname,
      "../scripts/validate-github-token.sh",
    );

    run("bash", [validatorPath], { encoding: "utf8", input: token });
  } catch {
    throw new Error(validationError);
  }
}
