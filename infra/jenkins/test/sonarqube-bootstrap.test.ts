import { readFileSync } from "node:fs";
import { resolve } from "node:path";

test("SonarQube bootstrap is wired to narrowly scoped Secrets Manager access", () => {
  const setup = readFileSync(
    resolve(__dirname, "../scripts/sonarqube-setup.sh"),
    "utf8",
  );
  const instanceStack = readFileSync(
    resolve(__dirname, "../lib/jenkins-stack.ts"),
    "utf8",
  );

  expect(setup).toContain("/usr/local/sbin/provision-sonarqube-instance.sh");
  expect(instanceStack).toContain(
    "props.secrets.sonarAdminPassword.grantRead(sonarqube.role)",
  );
  expect(instanceStack).toContain(
    "props.secrets.sonarToken.grantRead(sonarqube.role)",
  );
  expect(instanceStack).toContain(
    "props.secrets.sonarToken.grantWrite(sonarqube.role)",
  );
});
