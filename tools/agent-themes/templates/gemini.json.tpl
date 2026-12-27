{
  "name": "hyper-black",
  "type": "custom",
  "Background": "{{ background }}",
  "Foreground": "{{ bright_foreground }}",
  "LightBlue": "{{ bright_blue }}",
  "AccentBlue": "{{ blue }}",
  "AccentPurple": "{{ accent }}",
  "AccentCyan": "{{ cyan }}",
  "AccentGreen": "{{ green }}",
  "AccentYellow": "{{ yellow }}",
  "AccentRed": "{{ red }}",
  "Comment": "{{ muted }}",
  "Gray": "{{ dark_foreground }}",
  "DarkGray": "{{ mix background foreground 30% }}",
  "DiffAdded": "{{ mix background green 15% }}",
  "DiffRemoved": "{{ mix background red 15% }}",
  "GradientColors": ["{{ accent }}", "{{ orange }}"],
  "border": {
    "default": "{{ mix background foreground 30% }}",
    "focused": "{{ accent }}"
  }
}
