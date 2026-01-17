# DZ's Special Skills

A personal collection of skills for Claude Code and other AI coding agents. Skills are packaged instructions and scripts that extend agent capabilities across various domains.

Skills follow the [Agent Skills](https://agentskills.io/) format.

## Available Skills

### elite-task-planner

Break down complex projects into parallelizable stages with self-contained tasks. Designed for high-stakes, time-critical projects where you have unlimited developer/agent resources.

**Use when:**
- "Plan this project"
- "Break down this feature"
- "Create a task plan"
- "Parallelize this work"
- "Split this into tasks for multiple devs"

**Features:**
- Structures work into sequential stages with parallel tasks within each stage
- Each task includes description, acceptance criteria, context, and interfaces
- Tasks are self-contained enough for any developer to pick up cold
- Includes parallelization patterns (vertical slice, horizontal layer, contract-first, stub & implement)
- Risk register and open questions tracking

### elite-project-manager

Orchestrate parallel Claude Code instances to execute task plans. Spawns headless Claude instances for each task, manages stage dependencies, monitors progress, and generates execution reports.

**Use when:**
- "Execute this plan"
- "Run these tasks in parallel"
- "Orchestrate this project"
- "Spawn agents for this plan"
- "Run the elite-task-planner output"

**Features:**
- Generates bash orchestration scripts from task plans
- Spawns parallel Claude Code instances in headless mode (`claude -p`)
- Manages stage dependencies (Stage 2 waits for Stage 1)
- Real-time progress monitoring with colored output
- Captures logs, session IDs, and token usage for each task
- Generates markdown execution reports
- Handles failures gracefully with detailed error logs
- Supports task resumption via session IDs

**Workflow:**
1. **elite-task-planner** creates the plan with stages and tasks
2. **elite-project-manager** generates an orchestration script
3. Script spawns parallel Claude instances for each task in a stage
4. Waits for all tasks in a stage before proceeding to the next
5. Generates final execution report

## Installation

Skills are automatically discovered by Claude Code from specific directories. No installation command needed.

### Personal Skills (Available Across All Projects)

Copy skills to `~/.claude/skills/`:

```bash
# Clone the repo
git clone https://github.com/dzcodes/dzs-special-skills.git

# Copy a specific skill
cp -r dzs-special-skills/skills/elite-task-planner ~/.claude/skills/

# Or copy all skills
cp -r dzs-special-skills/skills/* ~/.claude/skills/
```

### Project Skills (Team Collaboration)

Copy skills to `.claude/skills/` in your repository:

```bash
mkdir -p .claude/skills
cp -r dzs-special-skills/skills/elite-task-planner .claude/skills/
```

Commit to version control so anyone cloning the repository gets access.

### Verify Installation

Ask Claude: "What skills are available?"

Claude will list all discovered skills with their descriptions.

### claude.ai

Add the skill to your project knowledge or paste the contents of `SKILL.md` into your conversation.

For network-dependent skills, you may need to allow domains:

1. Go to [claude.ai/admin-settings/capabilities](https://claude.ai/admin-settings/capabilities)
2. Add required domains

## Usage

Skills are automatically available once installed. Claude loads skill names and descriptions at startup and activates them when relevant tasks are detected.

**Examples:**
```
Plan this project for me
```
```
Execute this plan with parallel agents
```

## Skill Structure

Each skill contains:
- `SKILL.md` - Instructions for the agent (required)
- `scripts/` - Helper scripts for automation (optional)
- `references/` - Supporting documentation (optional)

## License

MIT
