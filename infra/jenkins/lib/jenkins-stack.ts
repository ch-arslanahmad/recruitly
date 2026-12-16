import { Duration, Stack, StackProps } from "aws-cdk-lib/core";
import { Construct } from "constructs";
import * as ec2 from "aws-cdk-lib/aws-ec2";

export class JenkinsStack extends Stack {
  constructor(scope: Construct, id: string, props?: StackProps) {
    super(scope, id, props);

    // using default VPC for Jenkins stack, you can also create a new VPC if needed
    const vpc = ec2.Vpc.fromLookup(this, "DefaultVpc", {
      isDefault: true,
    });

    // === Security Groups ===

    const jenkinsSg = new ec2.SecurityGroup(this, "JenkinsSecurityGroup", {
      vpc,
      description: "Security group for Jenkins",
      allowAllOutbound: true,
    });

    // port 22 and 8080 allowed to access from outside (jenkins)
    jenkinsSg.addIngressRule(ec2.Peer.anyIpv4(), ec2.Port.tcp(22), "SSH"); // formal word for inbound is ingress
    jenkinsSg.addIngressRule(ec2.Peer.anyIpv4(), ec2.Port.tcp(8080), "Jenkins"); // inbound rule

    const sonarSg = new ec2.SecurityGroup(this, "SonarQubeSecurityGroup", {
      vpc,
      description: "Security group for SonarQube",
      allowAllOutbound: true,
    });

    // port 22 and 9000 allowed to access from outside (sonarqube)
    sonarSg.addIngressRule(ec2.Peer.anyIpv4(), ec2.Port.tcp(22), "SSH");
    sonarSg.addIngressRule(ec2.Peer.anyIpv4(), ec2.Port.tcp(9000), "SonarQube");

    const dockerSg = new ec2.SecurityGroup(this, "DockerSecurityGroup", {
      vpc,
      description: "Security group for Docker deployment host",
      allowAllOutbound: true,
    });

    // port 22 and 9000 allowed to access from outside (docker)
    dockerSg.addIngressRule(ec2.Peer.anyIpv4(), ec2.Port.tcp(22), "SSH");
    dockerSg.addIngressRule(ec2.Peer.anyIpv4(), ec2.Port.tcp(80), "HTTP");
  }
}
