
echo "Setting up Finder Quick Actions..."

ICLOUD_ARCHIVE_ROOT="${HOME}/Library/Mobile Documents/com~apple~CloudDocs/Archive"

# Installs a Finder "Run Shell Script" Quick Action. Appears in Finder under
# the right-click menu > Quick Actions, for files/folders.
#
# Usage: install_quick_action_service "Service Name" "$SHELL_SCRIPT" ["uti1 uti2 ..."]
# The optional third argument limits the action to these file types (default: any item).
install_quick_action_service() {
	local SERVICE_NAME="$1"
	local COMMAND_STRING="$2"
	local FILE_TYPES="${3:-public.item}"
	local SERVICE_DIR="${HOME}/Library/Services/${SERVICE_NAME}.workflow/Contents"
	local TYPES_XML="" uti
	for uti in ${FILE_TYPES}; do
		TYPES_XML="${TYPES_XML}				<string>${uti}</string>
"
	done

	mkdir -p "${SERVICE_DIR}"

	# Info.plist: registers the workflow as a Finder service for files/folders.
	cat > "${SERVICE_DIR}/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>NSServices</key>
	<array>
		<dict>
			<key>NSMenuItem</key>
			<dict>
				<key>default</key>
				<string>${SERVICE_NAME}</string>
			</dict>
			<key>NSMessage</key>
			<string>runWorkflowAsService</string>
			<key>NSRequiredContext</key>
			<dict>
				<key>NSApplicationIdentifier</key>
				<string>com.apple.finder</string>
			</dict>
			<key>NSSendFileTypes</key>
			<array>
${TYPES_XML}			</array>
		</dict>
	</array>
</dict>
</plist>
PLIST

	# document.wflow: the Automator workflow. {{COMMAND_STRING}} is substituted below.
	cat > "${SERVICE_DIR}/document.wflow" <<'WFLOW'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>AMApplicationBuild</key>
	<string>523</string>
	<key>AMApplicationVersion</key>
	<string>2.10</string>
	<key>AMDocumentVersion</key>
	<string>2</string>
	<key>actions</key>
	<array>
		<dict>
			<key>action</key>
			<dict>
				<key>AMAccepts</key>
				<dict>
					<key>Container</key>
					<string>List</string>
					<key>Optional</key>
					<true/>
					<key>Types</key>
					<array>
						<string>com.apple.cocoa.string</string>
					</array>
				</dict>
				<key>AMActionVersion</key>
				<string>2.0.3</string>
				<key>AMApplication</key>
				<array>
					<string>Automator</string>
				</array>
				<key>AMParameterProperties</key>
				<dict>
					<key>COMMAND_STRING</key>
					<dict/>
					<key>CheckedForUserDefaultShell</key>
					<dict/>
					<key>inputMethod</key>
					<dict/>
					<key>shell</key>
					<dict/>
					<key>source</key>
					<dict/>
				</dict>
				<key>AMProvides</key>
				<dict>
					<key>Container</key>
					<string>List</string>
					<key>Types</key>
					<array>
						<string>com.apple.cocoa.string</string>
					</array>
				</dict>
				<key>ActionBundlePath</key>
				<string>/System/Library/Automator/Run Shell Script.action</string>
				<key>ActionName</key>
				<string>Run Shell Script</string>
				<key>ActionParameters</key>
				<dict>
					<key>COMMAND_STRING</key>
					<string>{{COMMAND_STRING}}</string>
					<key>CheckedForUserDefaultShell</key>
					<true/>
					<key>inputMethod</key>
					<integer>1</integer>
					<key>shell</key>
					<string>/bin/zsh</string>
					<key>source</key>
					<string></string>
				</dict>
				<key>BundleIdentifier</key>
				<string>com.apple.RunShellScript</string>
				<key>CFBundleVersion</key>
				<string>2.0.3</string>
				<key>CanShowSelectedItemsWhenRun</key>
				<false/>
				<key>CanShowWhenRun</key>
				<true/>
				<key>Category</key>
				<array>
					<string>AMCategoryUtilities</string>
				</array>
				<key>Class Name</key>
				<string>RunShellScriptAction</string>
				<key>InputUUID</key>
				<string>INPUT-UUID</string>
				<key>Keywords</key>
				<array>
					<string>Shell</string>
					<string>Script</string>
					<string>Command</string>
					<string>Run</string>
					<string>Unix</string>
				</array>
				<key>OutputUUID</key>
				<string>OUTPUT-UUID</string>
				<key>UUID</key>
				<string>ACTION-UUID</string>
				<key>arguments</key>
				<dict/>
				<key>isViewVisible</key>
				<integer>1</integer>
				<key>location</key>
				<string>309.000000:253.000000</string>
				<key>nibPath</key>
				<string>/System/Library/Automator/Run Shell Script.action/Contents/Resources/Base.lproj/main.nib</string>
			</dict>
			<key>isViewVisible</key>
			<integer>1</integer>
		</dict>
	</array>
	<key>connectors</key>
	<dict/>
	<key>workflowMetaData</key>
	<dict>
		<key>serviceInputTypeIdentifier</key>
		<string>com.apple.Automator.fileSystemObject</string>
		<key>serviceOutputTypeIdentifier</key>
		<string>com.apple.Automator.nothing</string>
		<key>serviceProcessesInput</key>
		<integer>0</integer>
		<key>workflowTypeIdentifier</key>
		<string>com.apple.Automator.servicesMenu</string>
	</dict>
</dict>
</plist>
WFLOW

	# Substitute the command string (XML-escape & < >) and fresh UUIDs.
	local ESCAPED
	ESCAPED=$(printf '%s' "${COMMAND_STRING}" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g')
	# The command goes in as an argument, not pasted into the Python source, so quotes in
	# it (e.g. a trailing "\$@") cannot break the string literal.
	python3 - "$SERVICE_DIR/document.wflow" "${ESCAPED}" <<'PYEOF' || { echo "✗ '${SERVICE_NAME}' Quick Action failed." >&2; return 1; }
import sys
path = sys.argv[1]
with open(path) as fh:
    data = fh.read()
data = data.replace("{{COMMAND_STRING}}", sys.argv[2])
import uuid
data = data.replace("INPUT-UUID", str(uuid.uuid4()).upper())
data = data.replace("OUTPUT-UUID", str(uuid.uuid4()).upper())
data = data.replace("ACTION-UUID", str(uuid.uuid4()).upper())
with open(path, "w") as fh:
    fh.write(data)
PYEOF

	echo "✓ '${SERVICE_NAME}' Quick Action installed."
}

# "Archive": prepends the file's modified date "YYYY-MM-DD " to its name (unless
# it already starts with one), then moves it into the iCloud Drive Archive year
# folder matching that date, e.g. .../Archive/2026.
read -r -d '' ARCHIVE_SCRIPT <<SCRIPT || true
for f in "\$@"; do
  base=\$(basename "\$f")
  if [[ "\$base" =~ ^([0-9]{4})-[0-9]{2}-[0-9]{2}\  ]]; then
    year="\${match[1]}"
  else
    modified_date=\$(stat -f "%Sm" -t "%Y-%m-%d" "\$f")
    year="\${modified_date:0:4}"
    base="\${modified_date} \$base"
  fi
  dest="${ICLOUD_ARCHIVE_ROOT}/\${year}"
  if [[ ! -d "\$dest" ]]; then
    continue
  fi
  mv -n "\$f" "\$dest/\$base"
done
SCRIPT
install_quick_action_service "Archive" "${ARCHIVE_SCRIPT}"

# "Send to reMarkable": uploads the selected PDFs/EPUBs to a reMarkable tablet over SSH,
# asking for the folder (and the title, for one file). See bin/send-to-remarkable.
# The action calls the script in this checkout; re-run this installer if the repo moves.
# The script reports its own errors in an alert, so the action ends with `|| true` to
# avoid a second, generic Automator error dialog.
REPO_DIR=$(cd "$(dirname "$0")" && pwd)
case "${REPO_DIR}" in
	*[\"\$\`\\]*)
		# The path is pasted into the generated zsh script; these characters would break
		# the quoting (or run as code).
		echo "✗ reMarkable Quick Actions skipped: the repo path contains \", \$, \` or \\: ${REPO_DIR}" >&2 ;;
	*)
		read -r -d '' REMARKABLE_SCRIPT <<SCRIPT || true
s="${REPO_DIR}/bin/send-to-remarkable"
if [[ ! -x "\$s" ]]; then
  osascript -e 'on run argv' -e 'display alert "Send to reMarkable" message ("Not found: " & item 1 of argv & ". Re-run install_quickactions.sh from the laptop-install repo.") as critical' -e 'end run' "\$s"
  exit 0
fi
"\$s" --choose "\$@" || true
SCRIPT
		install_quick_action_service "Send to reMarkable" "${REMARKABLE_SCRIPT}" \
			"com.adobe.pdf org.idpf.epub-container"

		# "Get from reMarkable": on a folder; asks which documents (newest first) and saves
		# them there as PDFs with the handwriting rendered in. See bin/get-from-remarkable.
		read -r -d '' REMARKABLE_GET_SCRIPT <<SCRIPT || true
s="${REPO_DIR}/bin/get-from-remarkable"
if [[ ! -x "\$s" ]]; then
  osascript -e 'on run argv' -e 'display alert "Get from reMarkable" message ("Not found: " & item 1 of argv & ". Re-run install_quickactions.sh from the laptop-install repo.") as critical' -e 'end run' "\$s"
  exit 0
fi
"\$s" --choose --reveal --output "\$1" || true
SCRIPT
		install_quick_action_service "Get from reMarkable" "${REMARKABLE_GET_SCRIPT}" \
			"public.folder" ;;
esac

# Remove the superseded Quick Actions.
rm -rf "${HOME}/Library/Services/Prepend Date.workflow" "${HOME}/Library/Services/Move to Archive.workflow"

# Refresh the Services menu so the new Quick Actions show up.
/System/Library/CoreServices/pbs -flush 2>/dev/null || true

echo "  Right-click a file/folder in Finder > Quick Actions."
