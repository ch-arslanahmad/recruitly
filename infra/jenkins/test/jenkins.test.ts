import * as cdk from "aws-cdk-lib/core";
import { Template } from "aws-cdk-lib/assertions";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { SecretsStack } from "../lib/secrets-stack";

test("SecretsStack creates four managed secrets and imports GitHub token", () => {
  const app = new cdk.App();
  const stack = new SecretsStack(app, "TestSecretsStack");
  // Inspect the synthesized template without creating anything in AWS.
  const template = Template.fromStack(stack);

  // Check the stack defines exactly the secret resources the project needs.
  template.resourceCountIs("AWS::SecretsManager::Secret", 4);

  // The GitHub token is external; SecretsStack must not create or delete it.
  for (const secretName of [
    "sonar-token",
    "sonarqube-admin-password",
    "docker-host-ssh",
    "jenkins-admin-password",
  ]) {
    template.hasResourceProperties("AWS::SecretsManager::Secret", {
      Name: secretName,
    });
  }
  template.hasResourceProperties("AWS::SecretsManager::Secret", {
    Name: "sonarqube-admin-password",
    GenerateSecretString: {
      PasswordLength: 32,
      ExcludeCharacters: "\"'\\/@ `",
    },
  });
  expect(stack.githubToken.secretName).toBe("github-token");
  template.hasResourceProperties("AWS::SecretsManager::Secret", {
    Name: "sonar-token",
    Tags: [
      {
        Key: "jenkins:credentials:type",
        Value: "string",
      },
    ],
  });
  template.hasResourceProperties("AWS::SecretsManager::Secret", {
    Name: "docker-host-ssh",
    Tags: [
      {
        Key: "jenkins:credentials:type",
        Value: "sshUserPrivateKey",
      },
      {
        Key: "jenkins:credentials:username",
        Value: "jenkins-deploy",
      },
    ],
  });
});

test("JCasC loads the branch-only Recruitly Multibranch job", () => {
  const casc = readFileSync(
    resolve(__dirname, "../config/jenkins.yaml"),
    "utf8",
  );
  const jobDsl = readFileSync(
    resolve(__dirname, "../config/jobs.groovy"),
    "utf8",
  );

  expect(casc).toContain("file: /usr/local/share/jenkins/jobs.groovy");
  expect(casc).toContain('url: "${JENKINS_URL}"');
  expect(casc).toContain("githubpluginconfig:");
  expect(casc).toContain('credentialsId: "github-token"');
  expect(casc).toContain("manageHooks: true");
  expect(jobDsl).toContain("multibranchPipelineJob('recruitly')");
  expect(jobDsl).toContain("scanCredentialsId('github-token')");
  expect(jobDsl).toContain("checkoutCredentialsId('github-token')");
  expect(jobDsl).toContain("repoOwner('ch-arslanahmad')");
  expect(jobDsl).toContain("repository('recruitly')");
  expect(jobDsl).toContain("includes('jenkins-ci/cd')");
  expect(jobDsl).toContain("scriptPath('Jenkinsfile')");

  // PR builds are deferred because the Jenkinsfile currently binds sonar-token.
  expect(jobDsl).toContain("buildOriginBranch(true)");
  expect(jobDsl).toContain("buildOriginBranchWithPR(false)");
  expect(jobDsl).toContain("buildOriginPRMerge(false)");
  expect(jobDsl).toContain("buildOriginPRHead(false)");
  expect(jobDsl).toContain("buildForkPRMerge(false)");
  expect(jobDsl).toContain("buildForkPRHead(false)");
});

test("Jenkinsfile deploys to the Docker host over the dedicated SSH credential", () => {
  const pipeline = readFileSync(
    resolve(__dirname, "../../../Jenkinsfile"),
    "utf8",
  );

  expect(pipeline).toContain("sshagent(credentials: ['docker-host-ssh'])");
  expect(pipeline).toContain("branch 'jenkins-ci/cd'");
  expect(pipeline).toContain("tar");
  expect(pipeline).toContain("ssh \"$REMOTE_USER@$DOCKER_HOST\"");
  expect(pipeline).toContain("docker compose up -d --build");
});
