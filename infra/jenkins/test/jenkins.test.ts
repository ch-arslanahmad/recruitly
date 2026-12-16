import * as cdk from "aws-cdk-lib/core";
import { Template } from "aws-cdk-lib/assertions";
import { SecretsStack } from "../lib/secrets-stack";

test("SecretsStack creates the four Jenkins secrets", () => {
  const app = new cdk.App();
  const stack = new SecretsStack(app, "TestSecretsStack");
  // Inspect the synthesized template without creating anything in AWS.
  const template = Template.fromStack(stack);

  // Check the stack defines exactly the secret resources the project needs.
  template.resourceCountIs("AWS::SecretsManager::Secret", 4);

  // Check that the stack defines the correct secret names.
  for (const secretName of [
    "github-token",
    "sonar-token",
    "docker-host-ssh",
    "jenkins-admin-password",
  ]) {
    template.hasResourceProperties("AWS::SecretsManager::Secret", {
      Name: secretName,
    });
  }

  template.hasResourceProperties("AWS::SecretsManager::Secret", {
    Name: "github-token",
    Tags: [
      {
        Key: "jenkins:credentials:type",
        Value: "string",
      },
    ],
  });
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
