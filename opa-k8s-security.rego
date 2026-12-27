package main

# Approved private registry prefix. Replace with your real registry.
approved_registry := "registry.example.com/"

# Conftest may give one document or a list of documents. Normalise both
# shapes into one set so every rule checks every document the same way.
documents contains doc if {
	is_array(input)
	doc := input[_]
}

documents contains input if {
	not is_array(input)
}

# Every container and init container in every Deployment.
containers contains container if {
	some doc in documents
	doc.kind == "Deployment"
	some container in doc.spec.template.spec.containers
}

containers contains container if {
	some doc in documents
	doc.kind == "Deployment"
	some container in doc.spec.template.spec.initContainers
}

# The image must come from the approved registry and be pinned by digest.
deny contains msg if {
	some container in containers
	not startswith(container.image, approved_registry)
	msg := sprintf("Container %q image must come from the approved registry", [container.name])
}

deny contains msg if {
	some container in containers
	not contains(container.image, "@sha256:")
	msg := sprintf("Container %q image must be pinned by sha256 digest", [container.name])
}

# The container must run as a non-root numeric user.
deny contains msg if {
	some container in containers
	not container.securityContext.runAsNonRoot == true
	msg := sprintf("Container %q must set runAsNonRoot to true", [container.name])
}

deny contains msg if {
	some container in containers
	not container.securityContext.runAsUser > 0
	msg := sprintf("Container %q must set a non-root numeric runAsUser", [container.name])
}

# The root filesystem must be read-only. Writable paths use narrow volumes.
deny contains msg if {
	some container in containers
	not container.securityContext.readOnlyRootFilesystem == true
	msg := sprintf("Container %q must set readOnlyRootFilesystem to true", [container.name])
}

# Privilege escalation must be blocked and all capabilities dropped.
deny contains msg if {
	some container in containers
	not container.securityContext.allowPrivilegeEscalation == false
	msg := sprintf("Container %q must set allowPrivilegeEscalation to false", [container.name])
}

deny contains msg if {
	some container in containers
	not "ALL" in container.securityContext.capabilities.drop
	msg := sprintf("Container %q must drop ALL Linux capabilities", [container.name])
}

# Privileged containers are forbidden in this application namespace.
deny contains msg if {
	some container in containers
	container.securityContext.privileged == true
	msg := sprintf("Container %q must not run privileged", [container.name])
}

# CPU and memory limits must exist so one pod cannot starve the node.
deny contains msg if {
	some container in containers
	not container.resources.limits.cpu
	msg := sprintf("Container %q must set a CPU limit", [container.name])
}

deny contains msg if {
	some container in containers
	not container.resources.limits.memory
	msg := sprintf("Container %q must set a memory limit", [container.name])
}

# Readiness and liveness probes must exist so Kubernetes can route traffic
# only to healthy pods and restart a stuck process.
deny contains msg if {
	some container in containers
	not container.readinessProbe
	msg := sprintf("Container %q must define a readiness probe", [container.name])
}

deny contains msg if {
	some container in containers
	not container.livenessProbe
	msg := sprintf("Container %q must define a liveness probe", [container.name])
}

# The pod must not share the host network, PID, or IPC namespaces.
deny contains msg if {
	some doc in documents
	doc.kind == "Deployment"
	pod := doc.spec.template.spec
	pod.hostNetwork == true
	msg := "Deployment must not use hostNetwork"
}

deny contains msg if {
	some doc in documents
	doc.kind == "Deployment"
	pod := doc.spec.template.spec
	pod.hostPID == true
	msg := "Deployment must not use hostPID"
}

deny contains msg if {
	some doc in documents
	doc.kind == "Deployment"
	pod := doc.spec.template.spec
	pod.hostIPC == true
	msg := "Deployment must not use hostIPC"
}

# A dedicated service account must be named. The default account is forbidden.
deny contains msg if {
	some doc in documents
	doc.kind == "Deployment"
	not doc.spec.template.spec.serviceAccountName
	msg := "Deployment must set a dedicated serviceAccountName"
}

deny contains msg if {
	some doc in documents
	doc.kind == "Deployment"
	doc.spec.template.spec.serviceAccountName == "default"
	msg := "Deployment must not use the default service account"
}

# The service account token must not be mounted unless the application
# truly calls the Kubernetes API.
deny contains msg if {
	some doc in documents
	doc.kind == "Deployment"
	not doc.spec.template.spec.automountServiceAccountToken == false
	msg := "Deployment must set automountServiceAccountToken to false"
}

# Workloads must declare a dedicated namespace, never the default namespace.
deny contains msg if {
	some doc in documents
	doc.kind in {"Deployment", "Service"}
	not doc.metadata.namespace
	msg := sprintf("%s %q must declare a dedicated namespace", [doc.kind, doc.metadata.name])
}

deny contains msg if {
	some doc in documents
	doc.kind in {"Deployment", "Service"}
	doc.metadata.namespace == "default"
	msg := sprintf("%s %q must not use the default namespace", [doc.kind, doc.metadata.name])
}

# The service must stay inside the cluster. Public access goes through the
# approved Ingress or Gateway with TLS, authentication, and WAF controls.
deny contains msg if {
	some doc in documents
	doc.kind == "Service"
	doc.spec.type == "NodePort"
	msg := "Service must not use NodePort; use ClusterIP behind the approved Ingress or Gateway"
}

deny contains msg if {
	some doc in documents
	doc.kind == "Service"
	doc.spec.type == "LoadBalancer"
	msg := "Service must not create a direct LoadBalancer; use the approved Ingress or Gateway"
}
