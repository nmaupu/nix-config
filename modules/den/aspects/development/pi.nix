{inputs, ...}: {
  den.aspects.pi = {
    homeManager = {
      pkgs,
      lib,
      config,
      ...
    }: let
      share = p: "${pkgs.pi-extensions}/share/pi/${p}";

      # Whole directory as a single store path: { name = source; } -> dir/name.
      linkDir = name: entries: pkgs.linkFarm "pi-agent-${name}" entries;
      fromDir = dir: names: lib.genAttrs names (n: "${dir}/${n}");

      # ~/.pi/agent/skills
      skills =
        fromDir "${pkgs.anthropic-skills}/skills" ["frontend-design"]
        // fromDir "${inputs.workmux}/skills" [
          "coordinator"
          "merge"
          "open-pr"
          "rebase"
          "workmux"
          "worktree"
        ];

      extensions = {
        plan-mode = share "extensions/plan-mode";
        subagent = share "extensions/subagent";
        "workmux-status.ts" = "${inputs.workmux}/resources/pi/extensions/workmux-status.ts";
      };

      # Agents for the subagent extension.
      agents = fromDir (share "agents") [
        "planner.md"
        "reviewer.md"
        "scout.md"
        "worker.md"
      ];

      prompts = fromDir (share "prompts") [
        "implement.md"
        "implement-and-review.md"
        "scout-and-plan.md"
      ];

      # What `pi install <source>` would add. Merged into ~/.pi/agent/settings.json
      # (which pi also writes to, so it cannot be a read-only link); pi installs
      # missing packages on next startup. Entries are matched by identity (version
      # / git ref ignored), so bumping a version replaces the previous one.
      # Removing an entry does not remove it from settings.json: `pi remove <source>`.
      piPackages = [
        "npm:pi-ollama-cloud@0.13.0"
        "npm:@aliou/pi-guardrails@0.19.0"
        "npm:@juicesharp/rpiv-ask-user-question@2.13.8"
        "npm:@juicesharp/rpiv-todo@2.13.8"
        "npm:pi-lens@4.4.3" # native tools (ast-grep) run thanks to programs.nix-ld
        "git:github.com/obra/superpowers@v7.0.0"
      ];

      # Settings forced into ~/.pi/agent/settings.json (deep-merged, these win).
      # Keys not listed here are left to pi / `/settings`.
      piSettings = {
        tuiMode = "regular"; # "regular" | "fullscreen" (default)
      };

      # Private, unmanaged settings (e.g. work skill directories) kept out of this
      # repo, like ~/.gitconfig-pro. Deep-merged last if present, e.g.:
      #   { "skills": ["~/work/pro/<org>/<repo>/plugins/<plugin>/skills"] }
      # Removing a key from it does not remove it from settings.json.
      privateSettingsFile = "${config.home.homeDirectory}/.pi/agent/settings.private.json";

      jqFilter = ''
        def id: (if type == "string" then . else .source end) | sub("@[^@/:]+$"; "");
        ($pkgs | map(id)) as $ids
        | .packages = ([(.packages // [])[] | select(id as $i | $ids | index($i) | not)] + $pkgs)
        | . * $settings * ($private[0] // {})
      '';
    in {
      home.packages = [pkgs.nodejs];
      home.file = {
        ".pi/agent/mcp.json".source = ./_files/pi/mcp.json;
        ".pi/agent/APPEND_SYSTEM.md".source = ./_files/pi/APPEND_SYSTEM.md;
        ".pi/agent/skills".source = linkDir "skills" skills;
        ".pi/agent/extensions".source = linkDir "extensions" extensions;
        ".pi/agent/agents".source = linkDir "agents" agents;
        ".pi/agent/prompts".source = linkDir "prompts" prompts;
      };

      home.activation.piPackages = lib.hm.dag.entryAfter ["writeBoundary"] ''
        dir="${config.home.homeDirectory}/.pi/agent"
        file="$dir/settings.json"
        if [ -n "''${DRY_RUN:-}" ]; then
          verboseEcho "Would merge pi packages and settings into $file"
        else
          mkdir -p "$dir"
          [ -f "$file" ] || echo '{}' > "$file"
          tmp="$file.hm-tmp"
          private="${privateSettingsFile}"
          [ -f "$private" ] || private=/dev/null
          ${pkgs.jq}/bin/jq --argjson pkgs '${builtins.toJSON piPackages}' \
            --argjson settings '${builtins.toJSON piSettings}' \
            --slurpfile private "$private" \
            '${jqFilter}' "$file" > "$tmp" && mv "$tmp" "$file"
        fi
      '';
    };
  };
}
