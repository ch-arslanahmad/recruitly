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
    "recruitly/jenkins/github-token",
    "recruitly/jenkins/sonar-token",
    "recruitly/jenkins/docker-host-ssh",
    "recruitly/jenkins/admin-password",
  ]) {
    template.hasResourceProperties("AWS::SecretsManager::Secret", {
      Name: secretName,
    });
  }
});
