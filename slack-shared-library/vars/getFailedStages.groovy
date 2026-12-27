// Returns the failed stage name for the Slack message.
// If the stage cannot be proven, it says so honestly.
def call(def currentBuild) {
    try {
        def execution = currentBuild.rawBuild.execution
        if (execution == null) {
            return 'unknown - check Stage View'
        }
        def failedStages = []
        execution.currentHeads.each { node ->
            def errorAction = node.getAction(
                org.jenkinsci.plugins.workflow.actions.ErrorAction
            )
            if (errorAction != null) {
                def labelAction = node.getAction(
                    org.jenkinsci.plugins.workflow.actions.LabelAction
                )
                if (labelAction != null && labelAction.displayName) {
                    failedStages.add(labelAction.displayName)
                }
            }
        }
        if (failedStages.isEmpty()) {
            return 'unknown - check Stage View'
        }
        return failedStages.unique().join(', ')
    } catch (err) {
        echo "Failed stage could not be read from the flow graph: ${err}"
        return 'unknown - check Stage View'
    }
}
