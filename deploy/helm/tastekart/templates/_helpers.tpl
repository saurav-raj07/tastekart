{{- define "tastekart.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "tastekart.fullname" -}}
{{- default (include "tastekart.name" .) .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "tastekart.labels" -}}
app.kubernetes.io/part-of: tastekart
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version | replace "+" "_" }}
{{- end }}

{{- define "tastekart.selectorLabels" -}}
app.kubernetes.io/part-of: tastekart
{{- end }}

{{- define "tastekart.configName" -}}
{{- printf "%s-config" (include "tastekart.fullname" .) }}
{{- end }}

{{- define "tastekart.secretName" -}}
{{- default "tastekart-secrets" .Values.secretName }}
{{- end }}
