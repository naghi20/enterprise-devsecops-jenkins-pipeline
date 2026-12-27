package main

# Approved private registry prefix. Replace with your real registry.
approved_registry := "registry.example.com/"

# Words that must never appear as environment variable names in a Dockerfile.
# Real secrets belong in Jenkins credentials or Vault, never in image layers.
secret_words := ["password", "passwd", "secret", "token", "api_key", "apikey", "private_key"]

# The base image must come from the approved private registry mirror.
deny contains msg if {
	some instruction in input
	instruction.Cmd == "from"
	image := instruction.Value[0]
	not startswith(image, approved_registry)
	msg := sprintf("Base image %q must come from the approved registry %q", [image, approved_registry])
}

# The base image must be pinned by digest, never by a floating tag alone.
deny contains msg if {
	some instruction in input
	instruction.Cmd == "from"
	image := instruction.Value[0]
	not contains(image, "@sha256:")
	msg := sprintf("Base image %q must be pinned by sha256 digest", [image])
}

# The latest tag is forbidden because it can change without a reviewed commit.
deny contains msg if {
	some instruction in input
	instruction.Cmd == "from"
	image := instruction.Value[0]
	contains(lower(image), ":latest")
	msg := sprintf("Base image %q must not use the latest tag", [image])
}

# ADD is forbidden. COPY is explicit and cannot fetch remote files.
deny contains msg if {
	some instruction in input
	instruction.Cmd == "add"
	msg := "Use COPY instead of ADD so the image contents are explicit"
}

# A USER instruction must exist, otherwise the container runs as root.
deny contains msg if {
	not has_user
	msg := "Dockerfile must set a non-root USER"
}

has_user if {
	some instruction in input
	instruction.Cmd == "user"
}

# The final USER must not be root, uid 0, or a root alias.
deny contains msg if {
	some instruction in input
	instruction.Cmd == "user"
	user := lower(instruction.Value[0])
	user in {"root", "0", "0:0", "root:root"}
	msg := sprintf("USER %q is root and is forbidden", [instruction.Value[0]])
}

# Secret-looking environment variables are forbidden in image layers.
deny contains msg if {
	some instruction in input
	instruction.Cmd == "env"
	some value in instruction.Value
	some word in secret_words
	contains(lower(value), word)
	msg := "Environment variable looks like a secret; use Jenkins credentials or Vault instead"
}

# Downloading a script and piping it into a shell is forbidden.
deny contains msg if {
	some instruction in input
	instruction.Cmd == "run"
	command := lower(concat(" ", instruction.Value))
	regex.match(`(curl|wget)[^|]*\|\s*(sh|bash)`, command)
	msg := "Do not pipe a downloaded script into a shell; pin and verify the artifact instead"
}

# Privilege escalation inside the build is forbidden.
deny contains msg if {
	some instruction in input
	instruction.Cmd == "run"
	command := lower(concat(" ", instruction.Value))
	contains(command, "sudo")
	msg := "Do not use sudo in the Dockerfile; fix ownership and permissions instead"
}
