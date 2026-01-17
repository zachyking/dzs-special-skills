#!/bin/bash
# ============================================================
# Elite Project Manager - Orchestration Script Template
#
# Usage: ./orchestrate.sh [plan.json]
#
# This script manages parallel Claude Code instances to execute
# a task plan. Customize the TASKS section for your project.
# ============================================================

set -e

PROJECT_DIR="$(pwd)"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
LOG_DIR="$PROJECT_DIR/.pm-logs/$TIMESTAMP"
MAX_PARALLEL=${MAX_PARALLEL:-10}
ALLOWED_TOOLS=${ALLOWED_TOOLS:-"Bash,Read,Edit,Write,Glob,Grep"}

mkdir -p "$LOG_DIR"

# ============================================================
# Colors
# ============================================================
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
BOLD='\033[1m'
NC='\033[0m'

# ============================================================
# Logging
# ============================================================
log_info()    { echo -e "${BLUE}[INFO]${NC}    $(date '+%H:%M:%S') $1" | tee -a "$LOG_DIR/orchestrator.log"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $(date '+%H:%M:%S') $1" | tee -a "$LOG_DIR/orchestrator.log"; }
log_error()   { echo -e "${RED}[ERROR]${NC}   $(date '+%H:%M:%S') $1" | tee -a "$LOG_DIR/orchestrator.log"; }
log_warn()    { echo -e "${YELLOW}[WARN]${NC}    $(date '+%H:%M:%S') $1" | tee -a "$LOG_DIR/orchestrator.log"; }
log_task()    { echo -e "${MAGENTA}[TASK]${NC}    $(date '+%H:%M:%S') $1" | tee -a "$LOG_DIR/orchestrator.log"; }

log_stage() {
    echo "" | tee -a "$LOG_DIR/orchestrator.log"
    echo -e "${CYAN}╔════════════════════════════════════════════════════════════╗${NC}" | tee -a "$LOG_DIR/orchestrator.log"
    echo -e "${CYAN}║  STAGE: $1$(printf '%*s' $((54 - ${#1})) '')║${NC}" | tee -a "$LOG_DIR/orchestrator.log"
    echo -e "${CYAN}╚════════════════════════════════════════════════════════════╝${NC}" | tee -a "$LOG_DIR/orchestrator.log"
    echo "" | tee -a "$LOG_DIR/orchestrator.log"
}

log_header() {
    echo ""
    echo -e "${BOLD}${CYAN}"
    echo "  ███████╗██╗     ██╗████████╗███████╗    ██████╗ ███╗   ███╗"
    echo "  ██╔════╝██║     ██║╚══██╔══╝██╔════╝    ██╔══██╗████╗ ████║"
    echo "  █████╗  ██║     ██║   ██║   █████╗      ██████╔╝██╔████╔██║"
    echo "  ██╔══╝  ██║     ██║   ██║   ██╔══╝      ██╔═══╝ ██║╚██╔╝██║"
    echo "  ███████╗███████╗██║   ██║   ███████╗    ██║     ██║ ╚═╝ ██║"
    echo "  ╚══════╝╚══════╝╚═╝   ╚═╝   ╚══════╝    ╚═╝     ╚═╝     ╚═╝"
    echo -e "${NC}"
    echo -e "  ${BOLD}Elite Project Manager - Parallel Task Orchestrator${NC}"
    echo ""
}

# ============================================================
# Task Execution
# ============================================================
run_task() {
    local task_id="$1"
    local task_name="$2"
    local task_prompt="$3"
    local task_log="$LOG_DIR/task_${task_id}.log"
    local task_json="$LOG_DIR/task_${task_id}.json"
    local task_status="$LOG_DIR/task_${task_id}.status"
    local start_time=$(date +%s)

    log_task "Starting: [$task_id] $task_name"
    echo "RUNNING" > "$task_status"

    # Execute Claude in headless mode
    if claude -p "$task_prompt" \
        --output-format json \
        --allowedTools "$ALLOWED_TOOLS" \
        > "$task_json" 2>> "$task_log"; then

        local end_time=$(date +%s)
        local duration=$((end_time - start_time))

        # Extract session info
        local session_id=$(jq -r '.session_id // "unknown"' "$task_json" 2>/dev/null || echo "unknown")
        local input_tokens=$(jq -r '.usage.input_tokens // 0' "$task_json" 2>/dev/null || echo "0")
        local output_tokens=$(jq -r '.usage.output_tokens // 0' "$task_json" 2>/dev/null || echo "0")

        echo "$session_id" > "$LOG_DIR/task_${task_id}.session"
        echo "COMPLETED" > "$task_status"

        # Log completion details
        {
            echo "---"
            echo "Task: $task_id - $task_name"
            echo "Status: COMPLETED"
            echo "Duration: ${duration}s"
            echo "Session: $session_id"
            echo "Tokens: $input_tokens in / $output_tokens out"
            echo "---"
        } >> "$LOG_DIR/completions.log"

        log_success "Completed: [$task_id] $task_name (${duration}s, session: ${session_id:0:8}...)"
        return 0
    else
        local exit_code=$?
        echo "FAILED" > "$task_status"

        {
            echo "---"
            echo "Task: $task_id - $task_name"
            echo "Status: FAILED (exit code: $exit_code)"
            echo "---"
        } >> "$LOG_DIR/failures.log"

        log_error "Failed: [$task_id] $task_name - check $task_log"
        return 1
    fi
}

# ============================================================
# Stage Execution (Parallel Tasks)
# ============================================================
run_stage() {
    local stage_name="$1"
    shift
    local task_specs=("$@")
    local task_count=${#task_specs[@]}

    log_stage "$stage_name"
    log_info "Spawning $task_count parallel Claude instances..."

    if [ $task_count -gt $MAX_PARALLEL ]; then
        log_warn "Task count ($task_count) exceeds MAX_PARALLEL ($MAX_PARALLEL)"
        log_warn "Consider breaking into smaller stages"
    fi

    local pids=()
    local task_ids=()

    # Spawn all tasks in parallel
    for spec in "${task_specs[@]}"; do
        IFS='|' read -r task_id task_name task_prompt <<< "$spec"
        run_task "$task_id" "$task_name" "$task_prompt" &
        pids+=($!)
        task_ids+=("$task_id")
    done

    log_info "All tasks spawned. Waiting for completion..."

    # Wait for all tasks and collect results
    local failed=0
    local succeeded=0
    for i in "${!pids[@]}"; do
        if wait "${pids[$i]}"; then
            ((succeeded++))
        else
            ((failed++))
        fi
    done

    echo ""
    if [ $failed -gt 0 ]; then
        log_error "Stage '$stage_name': $succeeded succeeded, $failed failed"
        return 1
    else
        log_success "Stage '$stage_name': All $succeeded tasks completed successfully"
        return 0
    fi
}

# ============================================================
# Progress Monitor
# ============================================================
start_monitor() {
    (
        while true; do
            sleep 15
            local running=$(grep -l "RUNNING" "$LOG_DIR"/*.status 2>/dev/null | wc -l | tr -d ' ')
            local completed=$(grep -l "COMPLETED" "$LOG_DIR"/*.status 2>/dev/null | wc -l | tr -d ' ')
            local failed=$(grep -l "FAILED" "$LOG_DIR"/*.status 2>/dev/null | wc -l | tr -d ' ')
            local total=$((running + completed + failed))

            if [ $total -gt 0 ]; then
                local pct=$((completed * 100 / total))
                echo -e "${BLUE}[MONITOR]${NC} Progress: $completed/$total completed ($pct%), $running running, $failed failed"
            fi
        done
    ) &
    MONITOR_PID=$!
}

stop_monitor() {
    if [ -n "$MONITOR_PID" ]; then
        kill $MONITOR_PID 2>/dev/null || true
    fi
}

# ============================================================
# Report Generation
# ============================================================
generate_report() {
    local report_file="$LOG_DIR/REPORT.md"

    local total_tasks=$(find "$LOG_DIR" -name "*.status" | wc -l | tr -d ' ')
    local completed=$(grep -l "COMPLETED" "$LOG_DIR"/*.status 2>/dev/null | wc -l | tr -d ' ')
    local failed=$(grep -l "FAILED" "$LOG_DIR"/*.status 2>/dev/null | wc -l | tr -d ' ')

    cat > "$report_file" << EOF
# Execution Report

**Generated:** $(date '+%Y-%m-%d %H:%M:%S')
**Log Directory:** $LOG_DIR

## Summary

| Metric | Value |
|--------|-------|
| Total Tasks | $total_tasks |
| Completed | $completed |
| Failed | $failed |
| Success Rate | $((completed * 100 / (total_tasks > 0 ? total_tasks : 1)))% |

## Task Results

EOF

    # Add individual task results
    for status_file in "$LOG_DIR"/*.status; do
        if [ -f "$status_file" ]; then
            local task_id=$(basename "$status_file" .status | sed 's/task_//')
            local status=$(cat "$status_file")
            local session_file="$LOG_DIR/task_${task_id}.session"
            local session="N/A"
            if [ -f "$session_file" ]; then
                session=$(cat "$session_file")
            fi
            echo "- **Task $task_id**: $status (session: \`${session:0:12}...\`)" >> "$report_file"
        fi
    done

    if [ $failed -gt 0 ]; then
        echo "" >> "$report_file"
        echo "## Failures" >> "$report_file"
        echo "" >> "$report_file"
        if [ -f "$LOG_DIR/failures.log" ]; then
            echo '```' >> "$report_file"
            cat "$LOG_DIR/failures.log" >> "$report_file"
            echo '```' >> "$report_file"
        fi
    fi

    log_info "Report saved to $report_file"
}

# ============================================================
# Cleanup & Signal Handling
# ============================================================
cleanup() {
    log_warn "Caught interrupt signal. Cleaning up..."
    stop_monitor

    # Kill any running Claude processes we spawned
    jobs -p | xargs -r kill 2>/dev/null || true

    generate_report
    log_info "Cleanup complete. Check $LOG_DIR for logs."
    exit 1
}

trap cleanup SIGINT SIGTERM

# ============================================================
# MAIN - CUSTOMIZE YOUR TASKS BELOW
# ============================================================

main() {
    log_header
    log_info "Project directory: $PROJECT_DIR"
    log_info "Log directory: $LOG_DIR"
    log_info "Max parallel tasks: $MAX_PARALLEL"
    log_info "Allowed tools: $ALLOWED_TOOLS"
    echo ""

    start_monitor

    # ════════════════════════════════════════════════════════
    # STAGE 1: [YOUR STAGE NAME]
    # ════════════════════════════════════════════════════════
    # Format: "task_id|task_name|full prompt for claude"
    #
    # run_stage "Stage 1: Foundation" \
    #     "1.1|Create DB Schema|You are working on Task 1.1: Create Database Schema..." \
    #     "1.2|Define API Types|You are working on Task 1.2: Define API Types..." \
    #     "1.3|Setup Project Structure|You are working on Task 1.3: Setup Project Structure..."
    #
    # if [ $? -ne 0 ]; then
    #     log_error "Stage 1 failed. Aborting."
    #     stop_monitor
    #     generate_report
    #     exit 1
    # fi

    # ════════════════════════════════════════════════════════
    # STAGE 2: [YOUR STAGE NAME]
    # ════════════════════════════════════════════════════════
    # run_stage "Stage 2: Implementation" \
    #     "2.1|Implement API|..." \
    #     "2.2|Implement UI|..."
    #
    # if [ $? -ne 0 ]; then
    #     log_error "Stage 2 failed. Aborting."
    #     stop_monitor
    #     generate_report
    #     exit 1
    # fi

    # ════════════════════════════════════════════════════════
    # STAGE 3: Integration
    # ════════════════════════════════════════════════════════
    # run_stage "Stage 3: Integration" \
    #     "3.1|Integration Tests|..."

    # ════════════════════════════════════════════════════════
    # EXAMPLE: Uncomment to test with a simple task
    # ════════════════════════════════════════════════════════
    run_stage "Stage 1: Test" \
        "1.1|Test Task|Create a file called test-output.txt with the text 'Hello from Task 1.1'"

    # ════════════════════════════════════════════════════════
    # Finish
    # ════════════════════════════════════════════════════════
    stop_monitor
    generate_report

    echo ""
    echo -e "${GREEN}╔════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${GREEN}║                    PROJECT COMPLETE                        ║${NC}"
    echo -e "${GREEN}╚════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    log_success "All stages completed successfully!"
    log_info "Full report: $LOG_DIR/REPORT.md"
}

main "$@"
