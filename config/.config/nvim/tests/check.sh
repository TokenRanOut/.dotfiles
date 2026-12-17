#!/bin/sh
set -eu
tests=$(CDPATH= cd -P "$(dirname "$0")" && pwd -P)
cd "$tests/.."

for suite in action_contract action_definitions action_counts action_native_input analysis_query analysis_documents analysis_outline analysis_sources analysis_selection analysis_status backend_contract backend_preparation backend_switch index_reuse navigation_contract view_contract project_context project_discovery project_jdk python_runtime workspace_projects tools_capability tools_plugin_contract; do
  nvim -u NONE -i NONE -n -l "tests/$suite.lua"
done
if [ "$(uname -s)" = Darwin ]; then
  nvim -u NONE -i NONE -n -l tests/input_source.lua
fi
sh tests/run.sh
