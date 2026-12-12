# zlist Examples

Common `zl` examples for listing, sorting, filtering, and long-view output.

## Basic Listing

**Standard list:**
```bash
zl
```

**Show all files with details, sorted by filename length:**
```bash
zl -la -s length
```

**Clean output without colors or icons:**
```bash
zl -p
```

**One name per line, handy for pipes:**
```bash
zl -1
zl -1p
```

## Long View

**Show the long view:**
```bash
zl -l
zl --long
```

**Hide permissions from the long view:**
```bash
zl -l --no-permissions
```

**Hide user from the long view:**
```bash
zl -l --no-user
```

**Hide group from the long view:**
```bash
zl -l --no-group
```

**Hide size from the long view:**
```bash
zl -l --no-size
```

**Hide time from the long view:**
```bash
zl -l --no-time
```

**Hide icon from the long view:**
```bash
zl -l --no-icon
```

**Show recursive directory sizes in long view:**
```bash
zl -l --du
```

**Sort by recursive directory size:**
```bash
zl --du -s size -l
```

## Recursive Listing

**Basic recursive listing with infinite depth:**
```bash
zl -R
```

**Limit recursion to 2 levels deep:**
```bash
zl -L 2
```

## Filtering

**Filter by file type:**
```bash
zl -d
zl -D
```

**Exclude some extensions:**
```bash
zl --ext zig,go,ts
```

**Match by name:**
```bash
zl --match test
```

**Filter files by size:**
```bash
zl --size lt:10K
zl --size gt:10K --size lte:2M
```

**Show files changed recently:**
```bash
zl --changed-within 7d
```

## Reports and Git

**Show summary report:**
```bash
zl --report
```

**Show Git status, which must be used with long view:**
```bash
zl -lg
```

## JSONL Output

One JSON object per line, useful for scripts, `jq`, and agents. By default it skips `stat` and only prints `path`, `name`, and `kind`.

**Basic JSONL listing:**
```bash
zl --jsonl
```

**Include full stat metadata (and drop fields you don't need):**
```bash
zl --jsonl -l
zl --jsonl -l --no-user --no-group --no-permissions
```

**Recursive scan, skipping gitignored files:**
```bash
zl --jsonl -R -I
zl --jsonl -R -I -L 2
```

**Recursive filter with a trailing summary line:**
```bash
zl --jsonl -R -I --match main --report
zl --jsonl -R -I -l --size gt:10K --report
```

**Pipe into `jq` (e.g. print paths of files larger than 10K):**
```bash
zl --jsonl -R -I -l --size gt:10K | jq -r '.path'
```

## Exit Status

By default `zl` exits `0` even when a filter matches nothing, and `2` on bad flags or missing paths. Pass `--exit-status` (similar to `jq -e`) to exit `1` when nothing matches. Works across all output modes.

**Branch directly in a shell script:**
```bash
if zl -R -I --size gt:10M --exit-status >/dev/null; then
    echo "found large files"
fi
```

**Use with `--jsonl` and `jq`:**
```bash
zl --jsonl -R -I --match main --exit-status | jq -r '.path'
```
