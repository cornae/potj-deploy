{{- define "potj-gateway.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | quote }}
app.kubernetes.io/name: potj-gateway
app.kubernetes.io/instance: {{ .Release.Name | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service | quote }}
app.kubernetes.io/part-of: prompts-on-the-job
{{- end }}

{{/* Hosts to serve: key -> FQDN, plus "apex" when enabled. */}}
{{- define "potj-gateway.hosts" -}}
{{- $hosts := dict }}
{{- range $key, $prefix := .Values.hosts }}
{{- $_ := set $hosts $key (printf "%s.%s" $prefix $.Values.domain) }}
{{- end }}
{{- if .Values.apex.enabled }}
{{- $_ := set $hosts "apex" .Values.domain }}
{{- end }}
{{- toJson $hosts }}
{{- end }}
