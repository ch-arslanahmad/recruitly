#!/usr/bin/env node
import * as cdk from "aws-cdk-lib/core";
import { JenkinsStack } from "../lib/jenkins-stack";
import { SecretsStack } from "../lib/secrets-stack";
import { assertGithubTokenIsValid } from "../lib/github-token-gate";

// Fail before constructing either stack, so synth and deploy use the same gate.
assertGithubTokenIsValid();
const app = new cdk.App();

// configure the target account and Region
// CDK_DEFAULT_ACCOUNT, is auto-added by the aws cli
const environment = {
  account: process.env.CDK_DEFAULT_ACCOUNT,
  region: "us-east-1",
};

const secretsStack = new SecretsStack(app, "SecretsStack", {
  env: environment,
});

new JenkinsStack(app, "JenkinsStack", {
  env: environment,
  secrets: {
    githubToken: secretsStack.githubToken,
    sonarToken: secretsStack.sonarToken,
    sonarAdminPassword: secretsStack.sonarAdminPassword,
    dockerHostSsh: secretsStack.dockerHostSsh,
    jenkinsAdminPassword: secretsStack.jenkinsAdminPassword,
  },
});
