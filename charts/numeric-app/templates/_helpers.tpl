{{- define "numeric-app.labels" -}}
app.kubernetes.io/name: numeric-app
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version }}
{{- end }}

{{- define "numeric-app.selectorLabels" -}}
app.kubernetes.io/name: numeric-app
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}
