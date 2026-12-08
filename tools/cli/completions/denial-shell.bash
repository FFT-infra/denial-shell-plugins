# Bash completion for denial-shell
_denial_shell_completions() {
  local cur prev cmd sub
  cur="${COMP_WORDS[COMP_CWORD]}"
  prev="${COMP_WORDS[COMP_CWORD-1]}"

  local top_cmds="status action panel preset theme launcher bus subscribe config pack palette usb hook list-actions help"

  if [[ ${COMP_CWORD} -eq 1 ]]; then
    if [[ "$cur" == -* ]]; then
      COMPREPLY=( $(compgen -W "-s --socket -f --ipc-file -h --help" -- "$cur") )
    else
      COMPREPLY=( $(compgen -W "$top_cmds" -- "$cur") )
    fi
    return
  fi

  cmd="${COMP_WORDS[1]}"
  sub="${COMP_WORDS[2]:-}"

  case "$prev" in
    -s|--socket|-f|--ipc-file)
      COMPREPLY=( $(compgen -f -- "$cur") )
      return
      ;;
  esac

  case "$cmd" in
    panel)
      if [[ ${COMP_CWORD} -eq 2 ]]; then
        COMPREPLY=( $(compgen -W "cc nc wifi bt volume battery clipboard settings about tray close" -- "$cur") )
      fi
      ;;
    theme)
      if [[ ${COMP_CWORD} -eq 2 ]]; then
        COMPREPLY=( $(compgen -W "dark light toggle" -- "$cur") )
      fi
      ;;
    preset)
      if [[ ${COMP_CWORD} -eq 2 ]]; then
        COMPREPLY=( $(compgen -W "mac win11 kde gnome hyprland niri" -- "$cur") )
      elif [[ ${COMP_CWORD} -eq 3 ]]; then
        COMPREPLY=( $(compgen -W "fresh" -- "$cur") )
      fi
      ;;
    bus)
      if [[ ${COMP_CWORD} -eq 2 ]]; then
        COMPREPLY=( $(compgen -W "demands workspaces windows media lyrics audio privacy network bluetooth battery power display tray notifications telemetry weather calendar storage palette clipboard wallpaper time shell script" -- "$cur") )
      fi
      ;;
    subscribe)
      COMPREPLY=( $(compgen -W "* workspaces windows media appearance notifications scripts bus.calendar bus.storage" -- "$cur") )
      ;;
    config)
      if [[ ${COMP_CWORD} -eq 2 ]]; then
        COMPREPLY=( $(compgen -W "get set list" -- "$cur") )
      fi
      ;;
    pack)
      if [[ ${COMP_CWORD} -eq 2 ]]; then
        COMPREPLY=( $(compgen -W "list status enable disable reload activate deactivate" -- "$cur") )
      fi
      ;;
    palette)
      if [[ ${COMP_CWORD} -eq 2 ]]; then
        COMPREPLY=( $(compgen -W "export restore" -- "$cur") )
      fi
      ;;
    usb)
      if [[ ${COMP_CWORD} -eq 2 ]]; then
        COMPREPLY=( $(compgen -W "list eject" -- "$cur") )
      fi
      ;;
    action)
      if [[ ${COMP_CWORD} -eq 2 ]]; then
        local actions
        actions="$(denial-shell list-actions 2>/dev/null)"
        COMPREPLY=( $(compgen -W "$actions" -- "$cur") )
      fi
      ;;
  esac
}

complete -F _denial_shell_completions denial-shell
