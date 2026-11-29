{{/*
Standard labels for every object. "component" is mongodb, meilisearch or
librechat; the selector labels pick one component's pods.
*/}}
{{- define "librechat.labels" -}}
app.kubernetes.io/name: {{ .component }}
app.kubernetes.io/part-of: librechat
app.kubernetes.io/managed-by: argocd
{{- end }}

{{- define "librechat.selectorLabels" -}}
app.kubernetes.io/name: {{ .component }}
app.kubernetes.io/part-of: librechat
{{- end }}
