multibranchPipelineJob('recruitly') {
    displayName('Recruitly')
    description('Builds and deploys Recruitly from the jenkins-ci/cd branch.')

    branchSources {
        github {
            id('recruitly-github-source')
            scanCredentialsId('github-token')
            checkoutCredentialsId('github-token')
            repoOwner('ch-arslanahmad')
            repository('recruitly')
            includes('jenkins-ci/cd')
            buildOriginBranch(true)
            // PRs are disabled until needed.
            buildOriginBranchWithPR(false)
            buildOriginPRMerge(false)
            buildOriginPRHead(false)
            buildForkPRMerge(false)
            buildForkPRHead(false)
        }
    }

    factory {
        workflowBranchProjectFactory {
            scriptPath('Jenkinsfile')
        }
    }
}
