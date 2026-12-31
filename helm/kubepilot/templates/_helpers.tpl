{{/* vim: set filetype=mustache: */}}

{{/*
Chart name, overridable with .Values.nameOverride
*/}}
{{- define "kubepilot.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Full release name. Release "kubepilot" + chart "kubepilot" -> "kubepilot"
(so `helm history kubepilot` and `kubectl -n kubepilot get deploy kubepilot` match).
*/}}
{{- define "kubepilot.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default .Chart.Name .Values.nameOverride -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Labels shared by every object in the chart.
*/}}
{{- define "kubepilot.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{ include "kubepilot.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: kubepilot-ai
{{- end -}}

{{/*
Selector labels - must stay stable across upgrades (they cannot be changed later).
*/}}
{{- define "kubepilot.selectorLabels" -}}
app.kubernetes.io/name: {{ include "kubepilot.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app: {{ include "kubepilot.fullname" . }}
{{- end -}}

{{/*
Image reference: repository + explicit tag, falling back to the chart appVersion.
A SHA tag is immutable, so every deploy is traceable to one git commit.
*/}}
{{- define "kubepilot.image" -}}
{{- $tag := default .Chart.AppVersion .Values.image.tag -}}
{{- printf "%s:%s" .Values.image.repository $tag -}}
{{- end -}}

{{/*
Name of the ConfigMap rendered by this chart.
*/}}
{{- define "kubepilot.configMapName" -}}
{{- printf "%s-config" (include "kubepilot.fullname" .) -}}
{{- end -}}
