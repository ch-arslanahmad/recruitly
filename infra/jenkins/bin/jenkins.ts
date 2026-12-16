#!/usr/bin/env node
import * as cdk from 'aws-cdk-lib/core';
import { JenkinsStack } from '../lib/jenkins-stack';

const app = new cdk.App();

// configure the target account and Region
// CDK_DEFAULT_ACCOUNT, is auto-added by the aws cli
new JenkinsStack(app, 'JenkinsStack', {
  env: {
    account: process.env.CDK_DEFAULT_ACCOUNT,
    region: 'us-east-1',
  },
});
