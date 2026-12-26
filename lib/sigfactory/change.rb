# frozen_string_literal: true
# rbs_inline: enabled

require "fileutils"
require "open3"
require "rbs"
require "set"

module Sigfactory
  # What a change of a project did since a commit: the lines it adds, and
  # what the signatures of that commit said. It asks git, reads the commit's
  # sig/sigfactory/ as it was committed, and runs nothing of the project
  # there: an older commit of an app may need another bundle, or none that
  # still installs. It decides nothing about types; TypedForms does.
  class Change
    # git cannot say what changed, with why.
    class Unknown < StandardError; end

    # The lines a change adds by path, and the lines it removes, as text.
    # @rbs!
    #   type lines = [Hash[String, Set[Integer]], Set[String]]

    # A place of a type: how it is kept in the tables below.
    # @rbs!
    #   type key = [Symbol, String, String]

    HUNK = /\A@@ -\d+(?:,(\d+))? \+(\d+)(?:,(\d+))? @@/ #: Regexp

    # @rbs @before: Written
    # @rbs @texts: Hash[String, String]
    # @rbs @ruby: Array[String]

    # The lines the change adds, by path. A line that the change also
    # removes, whatever its indentation, was moved and is no new code.
    attr_reader :added #: Hash[String, Set[Integer]]

    # The signature files of the commit, each as its text.
    attr_reader :signatures #: Array[String]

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
      texts = {} #: Hash[String, String]
      untracked = git(root, "ls-files", "-z", "--others", "--exclude-standard", "--", ".", ":(exclude)sig", ":(exclude).sigfactory") || ""
      untracked.split("\0").each { |path| added[path] = Set.new(1..File.foreach(File.join(root, path)).count) if File.file?(File.join(root, path)) }
      added.keep_if { |path, _| File.file?(File.join(root, path)) }
      added.each do |path, numbers|
        rows = File.readlines(File.join(root, path), encoding: "UTF-8")
        numbers.delete_if { removed.include?(rows[_1 - 1].to_s.scrub.strip) }
      end

      listed = (git(root, "ls-tree", "-r", "-z", "--name-only", base, "--", "sig/sigfactory") || "").split("\0")
      signatures = listed.select { _1.end_with?(".rbs") }
      raise Unknown, "#{base[0, 10]} holds no sig/sigfactory/, so nothing says which places had no type before; commit the output of `sigfactory rbs` there first" if signatures.empty?

      # A file with nothing but lines taken out, and one taken away, are in
      # no list of added lines. A moved file stands under both its paths.
      named = git(root, "diff", "--name-only", "--no-renames", "-z", "--relative", base, "--", "*.rb") or raise Unknown, "git diff #{base} failed"
      ruby = added.keys.grep(/\.rb\z/) | named.split("\0")
      held = contents(root, base, signatures + ruby)
      ruby.each { |path| held[path]&.then { texts[path] = _1 } }
      new(base, added, held.values_at(*signatures).compact, texts, ruby)
    end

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
      removed = Set.new #: Set[String]
      path = nil #: String?
      gone = 0
      new = 0
      at = 0
      diff.each_line(chomp: true) do |line|
        if gone.positive? && line.start_with?("-")
          gone -= 1
          removed << line[1..].to_s.strip
        elsif new.positive? && line.start_with?("+")
          new -= 1
          (added[path] ||= Set.new) << at if path
          at += 1
        elsif (hunk = HUNK.match(line))
          gone, at, new = (hunk[1] || 1).to_i, hunk[2].to_i, (hunk[3] || 1).to_i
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
    #: (String, Hash[String, Set[Integer]], Array[String], Hash[String, String], Array[String]) -> void
    def initialize(commit, added, signatures, texts, ruby)
      @commit = commit
      @added = added
      @signatures = signatures
      @before = Written.new(signatures)
      @texts = texts
      @ruby = ruby
    end

    #: (String) -> bool
    def handwritten?(root)
      list = self.class.git(root, "ls-tree", "-r", "-z", "--name-only", commit, "--", "sig") or raise Unknown, "cannot list sig/ at #{commit}"
      list.split("\0").any? { _1.end_with?(".rbs") && !_1.start_with?("sig/sigfactory/") }
    end

    # Only data from the commit goes into the comparison. The project file
    # and library collection are the ones the current command already reads.
    #: (String, String) -> void
    def copy_sources(root, target)
      list = self.class.git(root, "ls-tree", "-r", "-z", "--name-only", commit, "--", ".") or raise Unknown, "cannot list #{commit}"
      paths = list.split("\0").select { _1.end_with?(".rb", ".rbs", ".erb", ".rake") }
      raise Unknown, "cannot compare a path containing a newline" if paths.any? { _1.include?("\n") }

      self.class.contents(root, commit, paths).each do |path, text|
        file = File.join(target, path)
        FileUtils.mkdir_p(File.dirname(file))
        File.write(file, text)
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

    # What the commit's signatures gave a place, nil where it had none. An
    # instance variable with no type is in no signature, so one that a
    # changed file wrote before counts as `untyped` there.
    # @rbs kind: Symbol
    # @rbs owner: String
    # @rbs name: String
    #: (Symbol, String, String) -> String?
    def type_before(kind, owner, name)
      type = @before.type(kind, owner, name) and return type

      "untyped" if kind == :variable && @texts.each_value.any? { _1.match?(/#{Regexp.escape(name.delete_prefix("self."))}\b/) }
    end

    # The types that signature files write, by place: :result, :parameter,
    # or :variable, the owner, and the name as TypedForms::Place has it. Both
    # sides of a change are read this way, since the decisions of a run say
    # less than its files do: a parameter that takes any value is `top` in
    # the file alone.
    class Written
      # @rbs @types: Hash[key, String]

      # @rbs signatures: Array[String]
      #: (Array[String]) -> void
      def initialize(signatures)
        @types = {}
        signatures.each { |text| RBS::Parser.parse_signature(text).last.each { read(_1, "") } }
      end

      # @rbs kind: Symbol
      # @rbs owner: String
      # @rbs name: String
      #: (Symbol, String, String) -> String?
      def type(kind, owner, name) = @types.fetch([kind, owner, name], nil)

      private

      # @rbs declaration: untyped
      # @rbs outer: String
      #: (untyped, String) -> void
      def read(declaration, outer)
        case declaration
        when RBS::AST::Declarations::Class, RBS::AST::Declarations::Module
          named = declaration.name.to_s
          owner = named.start_with?("::") ? named : "#{outer}::#{named}"
          declaration.members.each do |member|
            case member
            when RBS::AST::Members::MethodDefinition then method(owner, member)
            when RBS::AST::Members::InstanceVariable then @types[[:variable, owner, member.name.to_s]] = member.type.to_s
            when RBS::AST::Members::ClassInstanceVariable then @types[[:variable, owner, "self.#{member.name}"]] = member.type.to_s
            else read(member, owner)
            end
          end
        end
      end

      # @rbs owner: String
      # @rbs member: RBS::AST::Members::MethodDefinition
      #: (String, RBS::AST::Members::MethodDefinition) -> void
      def method(owner, member)
        name = "#{"self." if member.kind == :singleton}#{member.name}"
        member.overloads.each do |overload|
          function = overload.method_type.type
          join([:result, owner, name], function.return_type)
          next unless function.is_a?(RBS::Types::Function)

          rests = [function.rest_positionals, function.rest_keywords].compact
          [*function.required_positionals, *function.optional_positionals, *function.trailing_positionals, *rests].each { |param| join([:parameter, owner, "#{name}(#{param.name})"], param.type) if param.name }
          function.required_keywords.merge(function.optional_keywords).each { |keyword, param| join([:parameter, owner, "#{name}(#{keyword})"], param.type) }
        end
      end

      # @rbs key: key
      # @rbs type: untyped
      #: (key, untyped) -> void
      def join(key, type)
        @types[key] = [@types[key], type.to_s].compact.uniq.join(" | ")
      end
    end
  end
end
