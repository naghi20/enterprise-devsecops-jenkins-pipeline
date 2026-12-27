// Sends one Slack message for the final pipeline result.
// The webhook value comes from the Jenkins credential ID slack-webhook-url.
// The secret value must never be written in Git or printed in the log.
import groovy.json.JsonOutput

def call(String status) {
    def emoji = env.emoji ?: ':information_source:'
    def failedStage = env.failedStage ?: 'unknown'
    def branch = env.BRANCH_NAME ?: 'unknown-branch'
    def commit = env.GIT_COMMIT ? env.GIT_COMMIT.take(12) : 'unknown-commit'
    def digest = env.IMAGE_DIGEST_REF ?: 'digest-not-created'
    def ticket = params.CHANGE_TICKET ?: 'no-change-ticket'
    def owner = env.TEAM_OWNER ?: 'REPLACE_ME_TEAM_OWNER'
    def runbook = env.RUNBOOK_URL ?: 'REPLACE_ME_RUNBOOK_URL'

    def lines = [
        "${emoji} *${status}* ${env.JOB_NAME} #${env.BUILD_NUMBER}",
        "Branch: `${branch}`  Commit: `${commit}`",
        "Image: `${digest}`",
        "Change ticket: `${ticket}`  Failed stage: `${failedStage}`",
        "Owner: ${owner}  Runbook: ${runbook}",
        "Build: ${env.BUILD_URL}"
    ]

    if (status == 'FAILURE' || status == 'UNSTABLE' || status == 'ABORTED') {
        lines.add('Action: open the failed stage log, read the archived evidence, and fix the root cause before rerunning.')
    }

    def payload = JsonOutput.toJson([text: lines.join('\n')])

    withCredentials([string(credentialsId: 'slack-webhook-url', variable: 'SLACK_WEBHOOK_URL')]) {
        writeFile file: 'slack-payload.json', text: payload
        sh '''
            set -eu
            curl -fsS --max-time 10 \
              -H 'Content-Type: application/json' \
              --data @slack-payload.json \
              "${SLACK_WEBHOOK_URL}" >/dev/null
            rm -f slack-payload.json
        '''
    }
}
