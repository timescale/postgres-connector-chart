{{- define "postgres-connector.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "postgres-connector.fullname" -}}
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

{{- define "postgres-connector.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "postgres-connector.labels" -}}
helm.sh/chart: {{ include "postgres-connector.chart" . }}
{{ include "postgres-connector.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- with .Values.commonLabels }}
{{ toYaml . }}
{{- end }}
{{- end -}}

{{/* Selector labels must be stable — they back the Deployment selector, which is immutable. */}}
{{- define "postgres-connector.selectorLabels" -}}
app.kubernetes.io/name: {{ include "postgres-connector.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{- define "postgres-connector.serviceAccountName" -}}
{{- if .Values.serviceAccount.create -}}
{{- default (include "postgres-connector.fullname" .) .Values.serviceAccount.name -}}
{{- else -}}
{{- default "default" .Values.serviceAccount.name -}}
{{- end -}}
{{- end -}}

{{/* The connectors list, checked. live-sync validates the rest when it starts. */}}
{{- define "postgres-connector.connectors" -}}
{{- $cfg := required "config: must be set (see live-sync/pkg/config/config.go for the schema)" .Values.config -}}
{{- if not (kindIs "map" $cfg) -}}
{{- fail "config: must be a YAML map matching live-sync/pkg/config/config.go" -}}
{{- end -}}
{{- if not (kindIs "slice" $cfg.connectors) -}}
{{- fail "config.connectors: must be a YAML list of connector entries" -}}
{{- end -}}
{{- if eq (len $cfg.connectors) 0 -}}
{{- fail "config.connectors: at least one connector must be defined" -}}
{{- end -}}
{{- range $cfg.connectors -}}
{{- $id := required "config.connectors[].id: must be set" .id -}}
{{- if and (hasPrefix "$" (dig "source" "database_url" "" .)) (dig "source" "ssh_config" nil .) -}}
{{- fail (printf "config.connectors[%s].source: ssh_config needs a literal database_url, not a $VAR reference" $id) -}}
{{- end -}}
{{- end -}}
{{- toJson $cfg.connectors -}}
{{- end -}}

{{- define "postgres-connector.connectorHash" -}}
{{- .id | sha256sum | trunc 8 -}}
{{- end -}}

{{/* At most 54 characters, so that a "-refresh" suffix fits in 63. */}}
{{- define "postgres-connector.connectorName" -}}
{{- printf "%s-%s" (include "postgres-connector.fullname" .root | trunc 45 | trimSuffix "-") (include "postgres-connector.connectorHash" .c) -}}
{{- end -}}

{{- define "postgres-connector.connectorSelectorLabels" -}}
{{ include "postgres-connector.selectorLabels" .root }}
app.kubernetes.io/component: {{ .component }}
postgres-connector.timescale.com/connector: {{ include "postgres-connector.connectorHash" .c }}
{{- end -}}

{{- define "postgres-connector.connectorLabels" -}}
{{- merge (include "postgres-connector.connectorSelectorLabels" . | fromYaml) (include "postgres-connector.labels" .root | fromYaml) | toYaml -}}
{{- end -}}

{{/*
The connection string of one side, with the SSH tunnel parameters. A $VAR
value stays as it is, because the pod env expands it.
*/}}
{{- define "postgres-connector.dsn" -}}
{{- $url := required (printf "config.connectors[%s].%s.database_url: must be set" .c.id .side) (dig .side "database_url" "" .c) -}}
{{- $ssh := dig .side "ssh_config" nil .c -}}
{{- if not $ssh -}}
{{- $url -}}
{{- else -}}
{{- $params := list (list "sshtunnel_host" (required "ssh_config.host: must be set" $ssh.host)) -}}
{{- with $ssh.port }}{{ $params = append $params (list "sshtunnel_port" (toString .)) }}{{ end -}}
{{- with $ssh.user }}{{ $params = append $params (list "sshtunnel_user" .) }}{{ end -}}
{{- with $ssh.password }}{{ $params = append $params (list "sshtunnel_password" .) }}{{ end -}}
{{- $key := required "ssh_config.private_key: must be set" $ssh.private_key -}}
{{- if hasPrefix "@" $key -}}
{{- $params = append $params (list "sshtunnel_private_key_file" (trimPrefix "@" $key)) -}}
{{- else -}}
{{- $params = append $params (list "sshtunnel_private_key_file" "/etc/connector/ssh/private_key") -}}
{{- end -}}
{{- with $ssh.host_key }}{{ $params = append $params (list "sshtunnel_host_key" .) }}{{ end -}}
{{- $url -}}
{{- if regexMatch "^postgres(ql)?://" $url -}}
{{- $sep := ternary "&" "?" (contains "?" $url) -}}
{{- range $i, $p := $params -}}
{{- ternary $sep "&" (eq $i 0) -}}{{ index $p 0 }}={{ index $p 1 | urlquery }}
{{- end -}}
{{- else -}}
{{- range $params }} {{ index . 0 }}='{{ index . 1 | replace "\\" "\\\\" | replace "'" "\\'" }}'{{ end -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
The container env for one connector. live-sync reads LIVE_SYNC_SOURCE and
LIVE_SYNC_TARGET, so the connection strings stay out of the process
arguments. They come after .Values.env, so that Kubernetes expands a $VAR
database_url from it.
*/}}
{{- define "postgres-connector.env" -}}
{{- with .root.Values.env }}
{{ toYaml . }}
{{- end }}
{{- range $side := list "source" "target" }}
{{- $dsn := include "postgres-connector.dsn" (dict "c" $.c "side" $side) }}
- name: LIVE_SYNC_{{ upper $side }}
{{- if hasPrefix "$" $dsn }}
  value: {{ printf "$(%s)" (trimPrefix "$" $dsn) | quote }}
{{- else }}
  valueFrom:
    secretKeyRef:
      name: {{ $.secretName }}
      key: {{ include "postgres-connector.connectorHash" $.c }}-{{ $side }}
{{- end }}
{{- end }}
- name: LIVE_SYNC_SUBSCRIPTION
  value: {{ .c.id | quote }}
{{- end -}}

{{- define "postgres-connector.secretData" -}}
{{- range $c := fromJsonArray (include "postgres-connector.connectors" .) }}
{{- $h := include "postgres-connector.connectorHash" $c }}
{{- range $side := list "source" "target" }}
{{- $dsn := include "postgres-connector.dsn" (dict "c" $c "side" $side) }}
{{- if not (hasPrefix "$" $dsn) }}
{{ $h }}-{{ $side }}: {{ $dsn | b64enc | quote }}
{{- end }}
{{- end }}
{{- $key := dig "source" "ssh_config" "private_key" "" $c }}
{{- if and $key (not (hasPrefix "@" $key)) }}
{{ $h }}-ssh-key: {{ $key | quote }}
{{- end }}
{{- end }}
{{- end -}}

{{/*
The run Deployments of the release whose connector is not in the config any
more. lookup returns nothing in helm template and in a client dry run.
*/}}
{{- define "postgres-connector.removedDeployments" -}}
{{- $ids := list -}}
{{- range fromJsonArray (include "postgres-connector.connectors" .) }}{{ $ids = append $ids .id }}{{ end -}}
{{- $removed := list -}}
{{- range (lookup "apps/v1" "Deployment" .Release.Namespace "").items -}}
{{- $labels := .metadata.labels | default dict -}}
{{- $id := dig "postgres-connector.timescale.com/connector-id" "" (.metadata.annotations | default dict) -}}
{{- if and $id (not (has $id $ids)) (eq (dig "app.kubernetes.io/instance" "" $labels) $.Release.Name) (eq (dig "app.kubernetes.io/name" "" $labels) (include "postgres-connector.name" $)) (eq (dig "app.kubernetes.io/component" "" $labels) "run") -}}
{{- $removed = append $removed . -}}
{{- end -}}
{{- end -}}
{{- toJson $removed -}}
{{- end -}}

{{/* The Secret entries of one connector are not in the pod spec, so a change to them restarts the pod through this checksum. */}}
{{- define "postgres-connector.checksum" -}}
{{- $c := .c -}}
{{- list (include "postgres-connector.dsn" (dict "c" $c "side" "source")) (include "postgres-connector.dsn" (dict "c" $c "side" "target")) (dig "source" "ssh_config" "private_key" "" $c) | toJson | sha256sum -}}
{{- end -}}

{{- define "postgres-connector.secretName" -}}
{{- include "postgres-connector.fullname" . }}-config
{{- end -}}

{{- define "postgres-connector.globalArgs" -}}
- --log-level={{ .Values.logLevel }}
{{- if .Values.logAsJSON }}
- --log-as-json
{{- end }}
{{- /* Not in values.yaml, so that its contract stays the same. */}}
{{- if not (dig "enabled" true (.Values.telemetry | default dict)) }}
- --disable-telemetry
{{- end }}
{{- end -}}

{{/*
The pod spec of one connector. Arguments: root, c, command, run (bool), and
uninstall (bool). The uninstall drop runs after Helm deletes the chart
Secret and ServiceAccount, so it reads the hook copy of the Secret and uses
the default ServiceAccount.
*/}}
{{- define "postgres-connector.podSpec" -}}
{{- $root := .root -}}
{{- $secretName := include "postgres-connector.secretName" $root -}}
{{- if .uninstall }}{{ $secretName = printf "%s-drop" (include "postgres-connector.fullname" $root) }}{{ end -}}
{{- $sshKey := dig "source" "ssh_config" "private_key" "" .c -}}
{{- $sshSecret := and $sshKey (not (hasPrefix "@" $sshKey)) -}}
{{- if or (not .uninstall) (not $root.Values.serviceAccount.create) }}
serviceAccountName: {{ include "postgres-connector.serviceAccountName" $root }}
{{- end }}
automountServiceAccountToken: false
restartPolicy: {{ if .run }}Always{{ else }}Never{{ end }}
terminationGracePeriodSeconds: {{ $root.Values.terminationGracePeriodSeconds }}
{{- with $root.Values.imagePullSecrets }}
imagePullSecrets:
  {{- toYaml . | nindent 2 }}
{{- end }}
securityContext:
  runAsNonRoot: true
  seccompProfile:
    type: RuntimeDefault
containers:
  - name: connector
    image: "{{ $root.Values.image.repository }}:{{ $root.Values.image.tag }}"
    imagePullPolicy: {{ $root.Values.image.pullPolicy }}
    securityContext:
      allowPrivilegeEscalation: false
      readOnlyRootFilesystem: true
      capabilities:
        drop:
          - ALL
    command:
      {{- toYaml .command | nindent 6 }}
    env:
      {{- include "postgres-connector.env" (dict "root" $root "c" .c "secretName" $secretName) | trim | nindent 6 }}
    {{- if .run }}
    ports:
      - name: metrics
        containerPort: {{ $root.Values.service.prometheusPort }}
        protocol: TCP
    startupProbe:
      httpGet:
        path: /metrics
        port: metrics
      periodSeconds: 5
      failureThreshold: 24
    livenessProbe:
      httpGet:
        path: /metrics
        port: metrics
      periodSeconds: 30
      failureThreshold: 3
    readinessProbe:
      httpGet:
        path: /metrics
        port: metrics
      periodSeconds: 10
      failureThreshold: 3
    {{- end }}
    terminationMessagePolicy: FallbackToLogsOnError
    resources:
      {{- toYaml $root.Values.resources | nindent 6 }}
    volumeMounts:
      - name: tmp
        mountPath: /tmp
      {{- if $sshSecret }}
      - name: ssh
        mountPath: /etc/connector/ssh
        readOnly: true
      {{- end }}
volumes:
  - name: tmp
    emptyDir: {}
  {{- if $sshSecret }}
  # 0444: the chart does not set the container user (OpenShift), so the user cannot own the file.
  - name: ssh
    secret:
      secretName: {{ $secretName }}
      items:
        - key: {{ include "postgres-connector.connectorHash" .c }}-ssh-key
          path: private_key
          mode: 0444
  {{- end }}
{{- with $root.Values.nodeSelector }}
nodeSelector:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- with $root.Values.tolerations }}
tolerations:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- with $root.Values.affinity }}
affinity:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- end -}}
