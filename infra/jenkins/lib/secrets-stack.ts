import { Stack, StackProps, Tags } from "aws-cdk-lib/core";
import { Construct } from "constructs";
import * as secretsmanager from "aws-cdk-lib/aws-secretsmanager";

export class SecretsStack extends Stack {
  readonly githubToken: secretsmanager.ISecret;
  readonly sonarToken: secretsmanager.Secret;
  readonly sonarAdminPassword: secretsmanager.Secret;
  readonly dockerHostSsh: secretsmanager.Secret;
  readonly jenkinsAdminPassword: secretsmanager.Secret;

  constructor(scope: Construct, id: string, props?: StackProps) {
    super(scope, id, props);

    // This externally managed secret must survive deleting this stack.
    this.githubToken = secretsmanager.Secret.fromSecretNameV2(
      this,
      "GitHubToken",
      "github-token",
    );

    this.sonarToken = new secretsmanager.Secret(this, "SonarToken", {
      secretName: "sonar-token",
      description: "SonarQube token used by Jenkins",
    });
    Tags.of(this.sonarToken).add("jenkins:credentials:type", "string");

    this.sonarAdminPassword = new secretsmanager.Secret(
      this,
      "SonarAdminPassword",
      {
        secretName: "sonarqube-admin-password",
        description: "Generated administrator password for SonarQube",
        generateSecretString: {
          passwordLength: 32,
          excludeCharacters: "\"'\\/@ `",
        },
      },
    );

    this.dockerHostSsh = new secretsmanager.Secret(this, "DockerHostSsh", {
      secretName: "docker-host-ssh",
      description: "SSH private key Jenkins uses to access the Docker host",
    });
    Tags.of(this.dockerHostSsh).add(
      "jenkins:credentials:type",
      "sshUserPrivateKey",
    );
    Tags.of(this.dockerHostSsh).add(
      "jenkins:credentials:username",
      "jenkins-deploy",
    );

    this.jenkinsAdminPassword = new secretsmanager.Secret(
      this,
      "JenkinsAdminPassword",
      {
        secretName: "jenkins-admin-password",
        description: "Password for the Jenkins administrator account",
      },
    );
  }
}
