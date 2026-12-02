#!/bin/sh
# Run the taskport matrix from the directory holding the signed copies. Each line is
# "parent-signing child-signing mode"; the RESULT lines are the summary.
cd "$(dirname "$0")"
run() {
    echo "=== parent=$1 child=$2 mode=$3"
    ./taskport-$1 parent $3 "$PWD/taskport-$2" 2>&1
    echo
}
run plain plain handoff-bootstrap   # macOS's model: the child hands over its own task port
run plain plain handoff-exc
run fx    fx    handoff-exc         # same, signed as Firefox is today
run fx    fx    tfp                 # control: get-task-allow children, no tfp entitlement
run tfp   fx    tfp                 # task_for_pid-allow on the parent only
run tfp   plain tfp                 # ... does the child need get-task-allow?
run stp   fx    tfp                 # system-task-ports: the broad one
run stp   plain tfp
