{{/*
Expand the name of the chart.
*/}}
{{- define "arda.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "arda.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "arda.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "arda.labels" -}}
helm.sh/chart: {{ include "arda.chart" . }}
{{ include "arda.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: arda-platform
{{- end }}

{{/*
Selector labels
*/}}
{{- define "arda.selectorLabels" -}}
app.kubernetes.io/name: {{ include "arda.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Resolve container image for a component: imageHelper (dict "root" . "image" .Values.gateway.image)
*/}}
{{- define "arda.image" -}}
{{- $root := .root -}}
{{- $img := .image -}}
{{- $tag := default $root.Values.image.tag $img.tag -}}
{{- if $root.Values.image.registry -}}
{{- printf "%s/%s:%s" (trimSuffix "/" $root.Values.image.registry) $img.repository $tag -}}
{{- else -}}
{{- printf "%s:%s" $img.repository $tag -}}
{{- end -}}
{{- end }}

{{/*
Service account name
*/}}
{{- define "arda.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "arda.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Secret name
*/}}
{{- define "arda.secretName" -}}
{{- if .Values.secrets.existingSecret }}
{{- .Values.secrets.existingSecret }}
{{- else }}
{{- printf "%s-secrets" (include "arda.fullname" .) }}
{{- end }}
{{- end }}

{{/*
Resolved infrastructure endpoints
*/}}
{{- define "arda.redpandaBrokers" -}}
{{- if .Values.redpanda.enabled -}}
{{- printf "%s-redpanda:%d" (include "arda.fullname" .) (int .Values.redpanda.kafkaPort) -}}
{{- else -}}
{{- .Values.redpanda.externalBrokers -}}
{{- end -}}
{{- end }}

{{- define "arda.vaultAddr" -}}
{{- if .Values.vault.enabled -}}
{{- printf "http://%s-vault:%d" (include "arda.fullname" .) (int .Values.vault.port) -}}
{{- else -}}
{{- .Values.vault.externalAddress -}}
{{- end -}}
{{- end }}

{{- define "arda.temporalAddr" -}}
{{- if .Values.temporal.enabled -}}
{{- printf "%s-temporal:%d" (include "arda.fullname" .) (int .Values.temporal.port) -}}
{{- else -}}
{{- .Values.temporal.externalAddress -}}
{{- end -}}
{{- end }}

{{- define "arda.otlpEndpoint" -}}
{{- if and .Values.observability.enabled .Values.observability.tempo.enabled -}}
{{- printf "http://%s-tempo:4318" (include "arda.fullname" .) -}}
{{- else -}}
{{- .Values.observability.externalOtlpEndpoint -}}
{{- end -}}
{{- end }}
