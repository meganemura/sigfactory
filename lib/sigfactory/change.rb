# frozen_string_literal: true
# rbs_inline: enabled

require "fileutils"
require "open3"
require "set"

module Sigfactory
  # What a change of a project did since a commit: the lines it adds, and
  # what the signatures of that commit said. It asks git, reads the commit's
  # sig/sigfactory/ as it was committed, and runs nothing of the project
  # there: an older commit of an app may need another bundle, or none that
  # still installs. PatchedSignatures parses the RBS once for both readers.
  class Change
    # git cannot say what changed, with why.
    class Unknown < StandardError; end

    # The lines a change adds by path, and the lines it removes, as text.
    # @rbs!
    #   type lines = [Hash[String, Set[Integer]], Hash[String, Set[String]]]

    HUNK = /\A@@ -\d+(?:,(\d+))? \+(\d+)(?:,(\d+))? @@/ #: Regexp

    # @rbs @texts: Hash[String, String]
    # @rbs @ruby: Array[String]
    # @rbs @yaml: Set[String]

    # The lines the change adds, by path. A line that the change also
    # removes, whatever its indentation, was moved and is no new code.
    attr_reader :added #: Hash[String, Set[Integer]]

    # The signature files of the commit, each as its text.
    attr_reader :signatures #: Array[String]

    # Every file that differs but what sigfactory writes, by its path.
    attr_reader :paths #: Set[String]

    # Each file that the change moves, by its new path, with the one it had.
    attr_reader :moves #: Hash[String, String]

    # The commit the change starts from.
    attr_reader :commit #: String

    # The change from where the branch left the ref to the files on disk,
    # committed or not, since an agent asks before it commits.
    # @rbs root: String
    # @rbs ref: String
    #: (String, String) -> Change
    def self.since(root, ref)
      # A ref that starts with a dash would be read as an option.
      base = git(root, "merge-base", "--end-of-options", ref, "HEAD") or raise Unknown, "git finds no commit that #{ref} and HEAD share; fetch the history of both (a shallow clone has none)"
      base = base.strip
      # The signatures are what the change says of itself, and no code of it.
      diff = git(root, "-c", "core.quotepath=off", "diff", "-U0", "-M", "--relative", "--no-color", "--no-ext-diff", "--src-prefix=a/", "--dst-prefix=b/", base, "--", ".", ":(exclude)sig", ":(exclude).sigfactory") or raise Unknown, "git diff #{base} failed"
      added, removed = lines(diff)
      # Keep Ruby renames out of the removed lines. Otherwise the same
      # deletion can also hide a new line in a second file. Git shows no
      # hunk for a pure rename, but a document becoming Ruby is new code.
      status = git(root, "diff", "-M", "--relative", "--name-status", "-z", "--no-ext-diff", base, "--", ".", ":(exclude)sig", ":(exclude).sigfactory") or raise Unknown, "git diff #{base} failed"
      deleted = [] #: Array[String]
      names = [] #: Array[String]
      moves = {} #: Hash[String, String]
      fields = status.split("\0")
      while (kind = fields.shift)
        path = fields.shift or raise Unknown, "incomplete git diff"
        names << path
        deleted << path if kind == "D"
        next unless kind.start_with?("R")

        destination = fields.shift or raise Unknown, "incomplete git diff"
        names << destination
        moves[destination] = path
        added[destination] = Set.new(1..File.foreach(File.join(root, destination)).count) if !Project.ruby?(path) && Project.ruby?(destination) && File.file?(File.join(root, destination))
      end
      texts = {} #: Hash[String, String]
      untracked = git(root, "ls-files", "-z", "--others", "--exclude-standard", "--", ".", ":(exclude)sig", ":(exclude).sigfactory") || ""
      pending = untracked.split("\0")
      pending.each { |path| added[path] = Set.new(1..File.foreach(File.join(root, path)).count) if File.file?(File.join(root, path)) }
      added.keep_if { |path, _| File.file?(File.join(root, path)) }

      listed = (git(root, "ls-tree", "-r", "-z", "--name-only", base, "--", "sig/sigfactory") || "").split("\0")
      signatures = listed.select { _1.end_with?(".rbs") }
      raise Unknown, "#{base[0, 10]} holds no sig/sigfactory/, so nothing says which places had no type before; commit the output of `sigfactory rbs` there first" if signatures.empty?

      # A file with nothing but lines taken out, and one taken away, are in
      # no list of added lines. A moved file stands under both its paths.
      ruby = (added.keys | names).select { _1.end_with?(".rb", ".ru", ".rake") }
      held = contents(root, base, signatures + ruby)
      ruby.each { |path| held[path]&.then { texts[path] = _1 } }
      # Git cannot pair an untracked destination with its deleted source.
      # Reserve exact moves first so they cannot cancel a second addition.
      missing = texts.slice(*deleted).keys.group_by { |path| texts.fetch(path) }
      unless missing.empty?
        pending.each do |path|
          next unless added.key?(path) && Project.ruby?(path)

          source = missing[File.read(File.join(root, path), encoding: "UTF-8")]&.shift
          next unless source

          moves[path] = source
          removed.delete(source)
          added.fetch(path).clear
        end
        # A file that moves with an edit, as git pairs two with half of their
        # lines alike. Its lines stay new code, as git would show them.
        left = missing.flat_map { |text, sources| sources.map { [_1, text] } }.to_h
        pending.each do |path|
          next if left.empty? || moves.key?(path) || !added.key?(path) || !Project.ruby?(path)

          text = File.read(File.join(root, path), encoding: "UTF-8")
          source, before = left.max_by { |_, one| alike(one, text) }
          next unless source && before && alike(before, text) >= 0.5

          moves[path] = source
          left.delete(source)
        end
      end
      moved = Set.new #: Set[String]
      removed.each_value { moved.merge(_1) }
      added.each do |path, numbers|
        next if numbers.empty? || moved.empty?

        rows = File.readlines(File.join(root, path), encoding: "UTF-8")
        numbers.delete_if { moved.include?(rows[_1 - 1].to_s.scrub.strip) }
      end
      yaml = names.select { _1.end_with?(".yml", ".yaml") }.to_set
      hand = git(root, "diff", "--relative", "--name-only", "--no-renames", "-z", "--no-ext-diff", base, "--", "sig", ":(exclude)sig/sigfactory") or raise Unknown, "git diff #{base} failed"
      new_hand = git(root, "ls-files", "-z", "--others", "--exclude-standard", "--", "sig", ":(exclude)sig/sigfactory") || ""
      paths = Set[*names, *untracked.split("\0"), *hand.split("\0"), *new_hand.split("\0")] #: Set[String]
      new(base, added, held.values_at(*signatures).compact, texts, ruby, yaml, paths, moves)
    end

    # The share of the lines that two texts have in common, of the longer one.
    # @rbs one: String
    # @rbs other: String
    #: (String, String) -> Float
    def self.alike(one, other)
      here, there = [one, other].map { |text| text.scrub.lines.map(&:strip).reject(&:empty?).tally }
      return 0.0 if here.nil? || there.nil? || here.empty? || there.empty?

      here.sum { |line, times| [times, there.fetch(line, 0)].min }.fdiv([here.values.sum, there.values.sum].max || 1)
    end
    private_class_method :alike

    # @rbs root: String
    # @rbs *command: String
    # @rbs input: String
    #: (String, *String, ?input: String) -> String?
    def self.git(root, *command, input: "")
      out, _, status = Open3.capture3("git", "-C", root, *command, stdin_data: input)
      status.success? ? out.force_encoding(Encoding::UTF_8).scrub : nil
    end

    # What the files held at the commit, by path; one git process reads them
    # all, since an app has some hundred signature files.
    # @rbs root: String
    # @rbs commit: String
    # @rbs paths: Array[String]
    #: (String, String, Array[String]) -> Hash[String, String]
    def self.contents(root, commit, paths)
      out, _, status = Open3.capture3("git", "-C", root, "cat-file", "--batch", stdin_data: paths.map { "#{commit}:./#{_1}\n" }.join, binmode: true)
      raise Unknown, "git cat-file failed on #{commit}" unless status.success?

      held = {} #: Hash[String, String]
      at = 0
      paths.each do |path|
        head = out.byteslice(at...out.index("\n", at)).to_s
        at += head.bytesize + 1
        size = head[/\A\h+ blob (\d+)\z/, 1]&.to_i or next
        held[path] = out.byteslice(at, size).to_s.force_encoding(Encoding::UTF_8).scrub
        at += size + 1
      end
      held
    end

    # Reads a diff with no lines of context. The counts of each hunk say
    # which lines belong to it, since a line of code may start with `++`.
    # @rbs diff: String
    #: (String) -> lines
    def self.lines(diff)
      added = {} #: Hash[String, Set[Integer]]
      removed = {} #: Hash[String, Set[String]]
      path = nil #: String?
      old = nil #: String?
      gone = 0
      new = 0
      at = 0
      diff.each_line(chomp: true) do |line|
        if gone.positive? && line.start_with?("-")
          gone -= 1
          (removed[old] ||= Set.new) << line[1..].to_s.strip if old
        elsif new.positive? && line.start_with?("+")
          new -= 1
          (added[path] ||= Set.new) << at if path
          at += 1
        elsif (hunk = HUNK.match(line))
          gone, at, new = (hunk[1] || 1).to_i, hunk[2].to_i, (hunk[3] || 1).to_i
        elsif line.start_with?("--- ")
          # Removing a code example from a document cannot move a Ruby line.
          old = line.delete_suffix("\t").delete_prefix("--- ")[%r{\Aa/(.*)\z}, 1]
          old = nil if old && !Project.ruby?(old)
        elsif line.start_with?("+++ ")
          path = line.delete_suffix("\t").delete_prefix("+++ ")[%r{\Ab/(.*)\z}, 1]
        end
      end
      [added, removed]
    end

    # @rbs commit: String
    # @rbs added: Hash[String, Set[Integer]]
    # @rbs signatures: Array[String]
    # @rbs texts: Hash[String, String]
    # @rbs ruby: Array[String]
    # @rbs yaml: Set[String]
    # @rbs paths: Set[String]
    # @rbs moves: Hash[String, String]
    #: (String, Hash[String, Set[Integer]], Array[String], Hash[String, String], Array[String], ?Set[String], ?Set[String], ?Hash[String, String]) -> void
    def initialize(commit, added, signatures, texts, ruby, yaml = Set.new, paths = Set.new, moves = {})
      @commit = commit
      @added = added
      @signatures = signatures
      @texts = texts
      @ruby = ruby
      @yaml = yaml
      @paths = paths
      @moves = moves
    end

    # The Steepfile as the commit had it.
    # @rbs root: String
    #: (String) -> String?
    def steepfile(root) = self.class.contents(root, commit, ["Steepfile"])["Steepfile"]

    #: (String) -> bool
    def handwritten?(root) = own_signatures(root).any?

    # The signature files of the app's own as the commit had them.
    # @rbs root: String
    #: (String) -> Array[String]
    def handwritten(root) = self.class.contents(root, commit, own_signatures(root)).values

    # The files that say which gems and which Ruby run sigfactory. Another
    # one there may take a type away with no change of the app's code.
    GEMS = %w[Gemfile Gemfile.lock gems.rb gems.locked rbs_collection.yaml rbs_collection.lock.yaml .ruby-version .tool-versions].freeze #: Array[String]

    # The ones of those that the change edits.
    #: () -> Array[String]
    def gems = GEMS & paths.to_a

    # Whether the change edits those and nothing else that could say what a
    # value is. Documents are text that no program reads.
    #: () -> bool
    def only_gems? = !gems.empty? && paths.all? { GEMS.include?(_1) || _1.end_with?(".md") }

    # Use the commit's code, including scripts without a Ruby extension.
    # Ignored code belongs to the environment of both checks. An ordinary
    # untracked file, like a new tracked file, belongs only to today's app.
    #: (String, String, ?context: Array[String]) -> void
    def copy_sources(root, target, context: [])
      list = self.class.git(root, "ls-tree", "-r", "-z", "--name-only", commit, "--", ".") or raise Unknown, "cannot list #{commit}"
      tracked = list.split("\0").to_set
      extra = context.to_set
      paths = tracked.select { |path| path.end_with?(".rbs") || Workspace.code_kind?(path) || extra.include?(path) }
      # Deleted files and files that lost their last ERB expression or
      # object tag are absent from the current workspace's code list.
      inspect_yaml = (@yaml & tracked) - paths
      paths.concat(inspect_yaml.to_a)
      raise Unknown, "cannot compare a path containing a newline" if paths.any? { _1.include?("\n") }

      self.class.contents(root, commit, paths).each do |path, text|
        next if inspect_yaml.include?(path) && !Workspace.yaml_code?(path, text)
        file = File.join(target, path)
        FileUtils.mkdir_p(File.dirname(file))
        File.write(file, text)
      end
      unless extra.subset?(tracked)
        ignored = self.class.git(root, "ls-files", "-z", "--others", "--ignored", "--exclude-standard", "--", ".") or raise Unknown, "cannot list ignored sources"
        (ignored.split("\0") & (extra - tracked).to_a).each do |path|
          # A signature that also parses as Ruby is still a current claim.
          next if path.end_with?(".rbs")

          file = File.join(target, path)
          FileUtils.mkdir_p(File.dirname(file))
          FileUtils.cp(File.join(root, path), file)
        end
      end
      %w[Steepfile rbs_collection.yaml rbs_collection.lock.yaml].each do |name|
        file = File.join(root, name)
        FileUtils.cp(file, target) if File.file?(file)
      end
      collection = File.join(root, ".gem_rbs_collection")
      File.symlink(collection, File.join(target, ".gem_rbs_collection")) if File.directory?(collection)
    end

    # The Ruby texts as the commit had them, from the ones on disk: only a
    # file that the change names had another text, or none.
    # @rbs now: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def ruby_before(now) = now.except(*@ruby).merge(@texts)

    private

    # @rbs root: String
    #: (String) -> Array[String]
    def own_signatures(root)
      list = self.class.git(root, "ls-tree", "-r", "-z", "--name-only", commit, "--", "sig") or raise Unknown, "cannot list sig/ at #{commit}"
      list.split("\0").select { _1.end_with?(".rbs") && !_1.start_with?("sig/sigfactory/") }
    end
  end
end
