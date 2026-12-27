# hyper-black for aider: Hyper pink input, white replies, hot red errors, orange warnings.
# Merge these keys into ~/.aider.conf.yml (install.sh --activate --only aider does it with yq).
dark-mode: true
user-input-color: "{{ accent }}"
assistant-output-color: "{{ bright_foreground }}"
tool-output-color: "{{ dark_foreground }}"
tool-error-color: "{{ red }}"
tool-warning-color: "{{ orange }}"
completion-menu-color: "{{ bright_foreground }}"
completion-menu-bg-color: "{{ lighter_background }}"
completion-menu-current-color: "{{ background }}"
completion-menu-current-bg-color: "{{ accent }}"
code-theme: fruity
