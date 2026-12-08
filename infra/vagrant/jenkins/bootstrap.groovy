import com.cloudbees.plugins.credentials.CredentialsScope
import com.cloudbees.plugins.credentials.SystemCredentialsProvider
import com.cloudbees.plugins.credentials.domains.Domain
import com.cloudbees.plugins.credentials.impl.UsernamePasswordCredentialsImpl
import hudson.model.User
import hudson.plugins.git.BranchSpec
import hudson.plugins.git.GitSCM
import hudson.plugins.git.UserRemoteConfig
import hudson.security.HudsonPrivateSecurityRealm
import hudson.triggers.SCMTrigger
import hudson.util.Secret
import jenkins.model.Jenkins
import jenkins.model.BuildDiscarderProperty
import hudson.tasks.LogRotator
import org.jenkinsci.plugins.plaincredentials.impl.StringCredentialsImpl
import org.jenkinsci.plugins.workflow.cps.CpsScmFlowDefinition
import org.jenkinsci.plugins.workflow.job.WorkflowJob

def j = Jenkins.get()
def input = new File('/run/seatly-jenkins-bootstrap')
if (!new File(input, 'pending').exists()) return
def text = { name -> new File(input, name).getText('UTF-8').trim() }
def user = User.getById('admin', true)
user.addProperty(HudsonPrivateSecurityRealm.Details.fromPlainPassword(text('admin')))
user.save()
def store = SystemCredentialsProvider.getInstance().getStore()
def put = { cred ->
    def domain = Domain.global()
    def old = store.getCredentials(domain).find { it.id == cred.id }
    if (!(old ? store.updateCredentials(domain, old, cred) : store.addCredentials(domain, cred))) {
        throw new IllegalStateException("Unable to save credential " + cred.id)
    }
}
def gitAvailable = new File(input, 'github').isFile()
if (gitAvailable) {
    put(new UsernamePasswordCredentialsImpl(CredentialsScope.GLOBAL, 'seatly-git', 'Seatly read-only checkout',
        'x-access-token', text('github')))
}
put(new StringCredentialsImpl(CredentialsScope.GLOBAL, 'seatly-deploy', 'Seatly DEV deploy token',
    Secret.fromString(text('deploy'))))
['seatly-dev': 'main', 'seatly-gate-demo': 'ci/660601-gate-demo'].each { name, branch ->
    def job = j.getItem(name) ?: j.createProject(WorkflowJob, name)
    def remote = new UserRemoteConfig('https://github.com/ahnaf00/Seatly.git', 'origin', null, 'seatly-git')
    def scm = new GitSCM([remote], [new BranchSpec('*/' + branch)], false, [], null, null, [])
    def definition = new CpsScmFlowDefinition(scm, 'Jenkinsfile')
    definition.lightweight = true
    job.definition = definition
    job.setDisabled(!gitAvailable)
    job.addProperty(new BuildDiscarderProperty(new LogRotator(-1, 20, -1, 20)))
    if (branch == 'main') job.addTrigger(new SCMTrigger('H/2 * * * *'))
    job.save()
}
new File(input, 'configured').text = 'ok\n'
