#!/usr/bin/env bash

set -o pipefail

show_help() {
    cat << EOF
Использование: $(basename "$0") [ОПЦИИ]

Консольная утилита для получения информации о пользователях и процессах системы.

Опции:
  -u, --users           Вывести список пользователей и их домашних директорий (по алфавиту)
  -p, --processes       Вывести список запущенных процессов (отсортированных по PID)
  -l, --log PATH        Перенаправить стандартный вывод (stdout) в файл PATH
  -e, --errors PATH     Перенаправить поток ошибок (stderr) в файл PATH
  -h, --help            Показать эту справку и завершить работу

Примеры:
  $(basename "$0") -u
  $(basename "$0") --processes --log processes.txt
  $(basename "$0") -u -p -l output.log -e errors.log
EOF
}

validate_file_path() {
    local target_path="$1"
    local dir_path touch_err

    if [[ -z "$target_path" ]]; then
        echo "Ошибка: указан пустой путь." >&2
        return 1
    fi

    if [[ -d "$target_path" ]]; then
        echo "Ошибка: путь '$target_path' является директорией, ожидался файл." >&2
        return 1
    fi

    dir_path=$(dirname -- "$target_path")
    if [[ ! -d "$dir_path" ]]; then
        echo "Ошибка: директория '$dir_path' не существует." >&2
        return 1
    fi

    if [[ -e "$target_path" ]]; then
        if [[ ! -w "$target_path" ]]; then
            echo "Ошибка: нет прав на запись в файл '$target_path'." >&2
            return 1
        fi
    else
        if [[ ! -w "$dir_path" || ! -x "$dir_path" ]]; then
            echo "Ошибка: нет прав на создание файла в директории '$dir_path'." >&2
            return 1
        fi
    fi

    if ! touch_err=$(touch -- "$target_path" 2>&1); then
        echo "Ошибка доступа к файлу '$target_path': ${touch_err#*: }" >&2
        return 1
    fi

    return 0
}

setup_errors() {
    local err_path="$1"
    validate_file_path "$err_path" || return 1

    : > "$err_path" 2>/dev/null
    exec 2>"$err_path"
}

setup_log() {
    local log_path="$1"
    validate_file_path "$log_path" || return 1

    : > "$log_path" 2>/dev/null
    exec 1>"$log_path"
}

show_users() {
    local users_raw

    if ! users_raw=$(getent passwd 2>&1); then
        echo "Ошибка при получении списка пользователей: $users_raw" >&2
        return 1
    fi

    echo "=== Пользователи и домашние директории ==="
    printf '%s\n' "$users_raw" \
        | awk -F: '{printf "%-25s %s\n", $1, $6}' \
        | LC_ALL=C sort -k1,1
}

show_processes() {
    local ps_out

    if ! ps_out=$(ps -eo pid,user,stat,comm --sort=pid 2>&1); then
        echo "Ошибка при получении списка процессов: $ps_out" >&2
        return 1
    fi

    echo "=== Запущенные процессы (сортировка по PID) ==="
    printf '%s\n' "$ps_out"
}

main() {
    if [[ $# -eq 0 ]]; then
        echo "Ошибка: не указаны аргументы. Используйте -h или --help для справки." >&2
        exit 1
    fi

    local parsed
    if ! parsed=$(getopt -o uphl:e: --long users,processes,help,log:,errors: -n "$(basename "$0")" -- "$@" 2>&1); then
        echo "Ошибка разбора аргументов: $parsed" >&2
        exit 1
    fi

    eval set -- "$parsed"

    local do_users=false
    local do_processes=false
    local do_help=false
    local log_path=""
    local err_path=""

    while true; do
        case "$1" in
            -u|--users)
                do_users=true
                shift
                ;;
            -p|--processes)
                do_processes=true
                shift
                ;;
            -h|--help)
                do_help=true
                shift
                ;;
            -l|--log)
                log_path="$2"
                shift 2
                ;;
            -e|--errors)
                err_path="$2"
                shift 2
                ;;
            --)
                shift
                break
                ;;
            *)
                echo "Неизвестная ошибка при обработке аргументов." >&2
                exit 1
                ;;
        esac
    done

    if [[ $# -gt 0 ]]; then
        echo "Ошибка: лишние аргументы: $*" >&2
        exit 1
    fi

    if [[ -n "$err_path" ]]; then
        setup_errors "$err_path" || exit 1
    fi

    if [[ -n "$log_path" ]]; then
        setup_log "$log_path" || exit 1
    fi

    if [[ "$do_help" == true ]]; then
        show_help
        exit 0
    fi

    if [[ "$do_users" == false && "$do_processes" == false ]]; then
        echo "Ошибка: не выбрано ни одно действие (-u, -p или -h)." >&2
        exit 1
    fi

    if [[ "$do_users" == true ]]; then
        show_users || exit 1
    fi

    if [[ "$do_processes" == true ]]; then
        show_processes || exit 1
    fi
}

main "$@"