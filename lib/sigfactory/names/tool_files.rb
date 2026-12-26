# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "run_patterns"
require_relative "../trees"

module Sigfactory
  # Pure: the app's texts by path in, the paths of the ones that never run
  # beside the app's code out. The readers that ask what the app may replace
  # or call read every file that Ruby could run, and these say nothing of it:
  #
  # - a file of settings, as an `.npmrc` with `min-release-age=3`, which Ruby
  #   would read as code;
  # - a Gemfile, which Bundler has run before a file of the app is loaded. It
  #   counts all the same where it opens a class or holds code for later;
  # - a file at the root with no ending of Ruby's, as an Aptfile or a
  #   Steepfile, which another tool reads. It counts where a text names it;
  # - a gem that the lock says lies under vendor/, which sigfactory reads as
  #   it reads the other gems of the bundle;
  # - the files of a deploy tool, and the ones kept as documentation. The tool
  #   runs them in a process of its own, with none of the app. They count
  #   where a text outside of them names one, or where one starts the app.
  #
  # One of the last three that names a constant of the app counts, whoever runs
  # it: a shell line, a recipe, and a container have more ways to run a file
  # than a reader can list, and what is run to use the app names a part of it.
  #
  # It knows Prism and nothing of files, Rails, or Steep.
  module ToolFiles
    # A line of a file of settings: a key and a plain word, a section, a
    # comment, or nothing. A `;` opens no comment here: the Ruby that a
    # Procfile, a Makefile, or a list of jobs hands to a program stands behind
    # one in the texts.
    SETTING = /\A\s*(?:[\w.@\/:-]+\s*=\s*[\w.@\/:,+-]*|\[[\w .:"\/-]+\]|\#.*)?\s*\z/ #: Regexp

    # The files that Bundler runs, by their names.
    GEMFILE = %r{(?:\A|/)(?:Gemfile|gems\.rb|[\w.-]+\.gemfile)\z} #: Regexp

    # What a Gemfile may leave behind for the app, as a word of its text.
    LEAVES = /\b(?:at_exit|trap|on_load|on_replace|TracePoint|ObjectSpace|Thread|Fiber|Module|Class|Object|Kernel|Monitor|define_method|define_singleton_method|\w*eval|\w*exec|prepend|extend|include|refine|using|autoload|const_set|send|__send__|public_send|method|set_trace_func|Signal|singleton_class|alias|alias_method|undef|undef_method|remove_method)\b|\$\w/ #: Regexp

    # Where a deploy tool and a reader of documentation look.
    PLACES = %r{\A(?:Capfile|config/deploy\.rb|config/deploy/.+|lib/capistrano/.+|docs?/.+)\z} #: Regexp

    # The files at the root that no Ruby of the app has to name: an ending of
    # Ruby's own, and the ones that Rake, a console, and SimpleCov look for.
    LOOKED_FOR = /\A(?:[^\/]+\.(?:rb|rake|ru|erb|gemspec)|[Rr]akefile|\.irbrc|\.pryrc|\.byebugrc|\.simplecov)\z/ #: Regexp

    # What starts the app in the process of a tool.
    STARTS = %r{config/(?:environment|application|boot)\b|\bRails\.|\brails/all\b|\bBundler\.require\b} #: Regexp

    # The files that hold commands or settings of the app and no Ruby, whose
    # text may name a folder to run.
    COMMANDS = %r{\A(?:bin|script|config)/(?!locales/)|\A(?:Procfile[\w.]*|Makefile)\z} #: Regexp

    # @rbs lock: String?
    #: (String?) -> Array[String]
    def self.locked(lock)
      lock.to_s.scan(%r{^PATH\n  remote: (?:\./)?vendor/\S+$}).map { "#{_1.to_s.split(" ").last.to_s.delete_prefix("./")}/" }
    end

    # The files of libraries the app may run directly. A normal require
    # on the installed load path stays a library reference. A path into
    # the installation itself, or a load with no known target, counts.
    # @rbs paths: Array[String]
    # @rbs texts: Hash[String, String]
    # @rbs installed: Regexp
    #: (Array[String], Hash[String, String], Regexp) -> Array[String]
    def self.loaded_gems(paths, texts, installed)
      return [] if paths.empty?

      runs = texts.flat_map { |path, text| RunPatterns.for_gems(path, text) }.uniq
      return paths if runs.include?(RunPatterns::EVERY)

      direct = runs.grep(installed)
      paths.select do |path|
        patterns = path.match?(installed) ? direct : runs
        !patterns.empty? && run?(path, patterns)
      end
    end

    # @rbs texts: Hash[String, String]
    # @rbs lock: String? -- the text of the lock beside the Gemfile
    # @rbs commands: Array[String] -- the texts of COMMANDS that are no Ruby
    #: (Hash[String, String], ?lock: String?, ?commands: Array[String]) -> Set[String]
    def self.of(texts, lock: nil, commands: [])
      gems = locked(lock)
      found = texts.keys.select { |path| gems.any? { path.start_with?(_1) } || settings?(path, texts.fetch(path)) || (path.match?(GEMFILE) && !leaves?(texts.fetch(path))) }.to_set
      placed = texts.keys.select { |path| !found.include?(path) && (path.match?(PLACES) || (!path.include?("/") && !path.match?(GEMFILE) && !path.match?(LOOKED_FOR) && !texts.fetch(path).start_with?("#!"))) }
      return found if placed.empty?

      others = texts.except(*placed, *found.to_a)
      naming = naming(placed, texts, others)
      others = others.merge(texts.slice(*naming))
      patterns = others.transform_values { RunPatterns.of(_1) }
      runs = patterns.values.flatten.uniq
      # An autoloader reads a file of lib/ for the constant of its name.
      apart = placed.none? { _1.start_with?("lib/") && writes?(texts.fetch(_1), :Capistrano) }
      # A Gemfile names folders too, and Bundler runs it in the app's process.
      asked = texts.except(*(placed - naming))
      # A text that starts the app, or that another one names, may hand the
      # rest of its folder on, and a list of the folder's files gives all.
      placed.group_by { folder(_1) }.each do |folder, paths|
        next if (folder == "capistrano" && !apart) || paths.any? { texts.fetch(_1).b.match?(STARTS) } || paths.any? { |path| run?(path, runs) || others.each_value.any? { named?(path, _1.b) } }
        next if handed?(folder, paths, asked, commands)
        next if starts?(paths.map { texts.fetch(_1) }, others, patterns)

        found.merge(paths - naming)
      end
      found
    end

    # A recipe of a deploy tool, wherever it lies.
    RECIPE = %r{(?:\A|/)(?:Capfile\z|deploy\.rb\z|deploy/|capistrano/)} #: Regexp

    # A constant's name, in code or in a string.
    CONSTANT = /(?<![A-Za-z0-9_])[A-Z]\w*/n #: Regexp

    # The first word of a string with a plain word behind it, as in "Link the
    # settings": as Ruby it is a call of a method, and as a line of a shell a
    # command, so it is no constant in either.
    SENTENCE = /\A([A-Z]\w*) +(?!(?:if|unless|while|until|rescue|and|or|then|do|in|end)\b)[a-z]\w*(?: |\z)/n #: Regexp

    # The files whose code or strings hold the name of a constant that the
    # app's other texts define at the top level: one in a module is reached
    # by the module's name.
    # @rbs paths: Array[String]
    # @rbs texts: Hash[String, String]
    # @rbs others: Hash[String, String]
    #: (Array[String], Hash[String, String], Hash[String, String]) -> Array[String]
    def self.naming(paths, texts, others)
      # `set :user` of a deploy tool is a setting of its own, in an example too.
      held = paths.to_h { |path| [path, constants(texts.fetch(path)) | (path.match?(RECIPE) ? [] : spelled(texts.fetch(path)))] }
      asked = held.each_value.reduce(Set.new) { _1 | _2 } #: Set[String]
      return [] if asked.empty?

      asking = /\b(?:#{asked.map { Regexp.escape(_1) }.join("|")})\b/n
      defined = others.each_value.select { _1.b.match?(asking) }.reduce(Set.new) { |found, text| found | defined_in(text) } #: Set[String]
      paths.select { held.fetch(_1).intersect?(defined) }
    end
    private_class_method :naming

    # The constants that a symbol or a whole string may be the lower-case name
    # of, one or many, as `:line_items.to_s.classify` and `create(:order)`
    # take it.
    # @rbs text: String
    #: (String) -> Set[String]
    def self.spelled(text)
      nodes = [Trees.of(text).value] #: Array[Prism::Node]
      nodes.each_with_object(Set.new) do |node, found|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)

        word = node.unescaped.b[%r{\A\s*([a-z]\w*)(?:/\w+)*\s*\z}n, 1] or next
        [word, word.delete_suffix("s"), word.delete_suffix("es"), word.sub(/ies\z/, "y")].each { |one| found << one.split("_").map(&:capitalize).join.force_encoding(Encoding::UTF_8) }
      end
    end
    private_class_method :spelled

    # The names of constants that a text holds outside its comments.
    # @rbs text: String
    #: (String) -> Set[String]
    def self.constants(text)
      result = Trees.of(text)
      bytes = text.b
      # Prose and a template have comments of another kind, or none.
      result.comments.each { |each| bytes[each.location.start_offset...each.location.end_offset] = " " * each.location.length } if result.success?
      nodes = result.success? ? [result.value] : [] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::StringNode) && (first = node.content_loc.slice.b[SENTENCE, 1])

        bytes[node.content_loc.start_offset, first.length] = " " * first.length
      end
      bytes.scan(CONSTANT).flatten.compact.to_set
    end
    private_class_method :constants

    # The constants that a text defines at the top level, in a block too, and
    # the ones it may set by a name.
    # @rbs text: String
    #: (String) -> Set[String]
    def self.defined_in(text)
      found = Set.new #: Set[String]
      pending = [[Trees.of(text).value, true]] #: Array[[Prism::Node, bool]]
      pending.each do |node, top|
        inside = top
        case node
        when Prism::ClassNode, Prism::ModuleNode
          name = node.constant_path.slice
          found << name.delete_prefix("::")[/\A\w+/].to_s if top || name.start_with?("::")
          inside = false
        when Prism::ConstantWriteNode, Prism::ConstantTargetNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode
          found << node.name.to_s if top
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
          found << node.target.slice.delete_prefix("::")[/\A\w+/].to_s
        when Prism::ConstantPathTargetNode
          found << node.slice.delete_prefix("::")[/\A\w+/].to_s
        when Prism::CallNode
          given = node.arguments&.arguments || [] #: Array[Prism::Node]
          found.merge(given.first(2).filter_map { _1.unescaped if _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }) if [node.name.to_s, given.first&.slice.to_s.delete("\"':")].include?("const_set")
        end
        node.compact_child_nodes.each { pending << [_1, inside] }
      end
      found
    end
    private_class_method :defined_in

    # Whether a text may hand the folder to something that runs its files. A
    # file at the root has a name of its own (named?).
    # @rbs folder: String
    # @rbs paths: Array[String]
    # @rbs texts: Hash[String, String]
    # @rbs commands: Array[String]
    #: (String, Array[String], Hash[String, String], Array[String]) -> bool
    def self.handed?(folder, paths, texts, commands)
      return false unless folder == "capistrano" || paths.first.to_s.include?("/")

      word = %r{(?<![\w.-])(?:#{folder == "capistrano" ? "lib/capistrano|config/deploy" : "#{folder}/"})}n
      texts.any? { |path, text| holds?(folder, paths, path, text) } || commands.any? { _1.b.gsub(%r{^\s*#.*$|\w+://\S*}n, "").match?(word) }
    end
    private_class_method :handed?

    # Files a gem loads from outside its source folders, including files
    # loaded by such a file. An unrelated example or test stays separate.
    # @rbs sources: Array[String]
    # @rbs outside: Hash[String, String]
    #: (Array[String], Hash[String, String]) -> Hash[String, String]
    def self.loaded(sources, outside)
      reached = {} #: Hash[String, String]
      until outside.empty?
        patterns = sources.flat_map { RunPatterns.of(_1) }.map { _1.squeeze("/") }.uniq
        # Kernel itself can be kept under another name, or the method
        # selected through send. Count a path spelled in such a source.
        indirect = sources.filter_map do |text|
          text.b.squeeze("/").gsub("/./", "/") if text.b.match?(/\b(?:load|require|require_relative|send|__send__|public_send|method)\b/n)
        end
        break if patterns.empty? && indirect.empty?

        found = outside.select { |path, _| run?(path, patterns) || indirect.any? { named?(path, _1) } }
        break if found.empty?

        reached.merge!(found)
        outside = outside.except(*found.keys)
        sources = found.values
      end
      reached
    end

    # Whether one of the texts runs a file of the app that starts it, itself
    # or by another file that it runs.
    # @rbs texts: Array[String]
    # @rbs others: Hash[String, String]
    # @rbs patterns: Hash[String, Array[String]]
    #: (Array[String], Hash[String, String], Hash[String, Array[String]]) -> bool
    def self.starts?(texts, others, patterns)
      seen = Set.new #: Set[String]
      run = texts.flat_map { RunPatterns.of(_1) }.uniq
      until run.empty?
        reached = others.keys.select { |path| !seen.include?(path) && run?(path, run) }
        return true if reached.any? { others.fetch(_1).b.match?(STARTS) }

        seen.merge(reached)
        run = reached.flat_map { patterns.fetch(_1) }.uniq
      end
      false
    end
    private_class_method :starts?

    # Whether a text writes a constant or reads one, by its name.
    # @rbs text: String
    # @rbs name: Symbol
    #: (String, Symbol) -> bool
    def self.writes?(text, name)
      nodes = [Trees.of(text).value] #: Array[Prism::Node]
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::ConstantWriteNode, Prism::ConstantTargetNode, Prism::SymbolNode then (node.is_a?(Prism::SymbolNode) ? node.unescaped : node.name).to_s == name.to_s
        else false
        end
      end
    end
    private_class_method :writes?

    # The parts of a path that lead to the files of a deploy tool.
    DEPLOY = %w[capistrano deploy deploy.rb].freeze #: Array[String]

    # Whether a Ruby text holds the name of a folder as a part of a path in a
    # string, whoever is given the string: an autoloader, Rake, a list of
    # views. The names of the deploy tool are words that a gem and a task
    # have too, so they count in a path or beside the other parts of one.
    # @rbs folder: String
    # @rbs paths: Array[String] -- the files of the folder
    # @rbs path: String
    # @rbs text: String
    #: (String, Array[String], String, String) -> bool
    def self.holds?(folder, paths, path, text)
      parts = folder == "capistrano" ? DEPLOY : [folder]
      return false if path.end_with?(".yml", ".yaml") || !text.b.match?(/\b(?:#{parts.join("|")})\b/n)

      asked = Set.new.compare_by_identity #: Set[Prism::Node]
      nodes = [Trees.of(text).value] #: Array[Prism::Node]
      nodes.any? do |node|
        # RSpec prints as "doc" by the setting that it writes for each app.
        next false if node.is_a?(Prism::CallNode) && node.name == :default_formatter=

        nodes.concat(node.compact_child_nodes)
        joined = [] #: Array[Prism::Node]
        joined = node.arguments&.arguments || joined if node.is_a?(Prism::CallNode) && %i[join expand_path / +].include?(node.name)
        spelled = joined.map { |each| each.is_a?(Prism::StringNode) ? each.unescaped : "*" }
        from = spelled.index { parts.include?(_1) }
        next true if from && leads?(spelled.drop(from).join("/").split("/"), paths)

        asked.merge(joined) if from
        next false unless node.is_a?(Prism::StringNode) && !asked.include?(node)

        written = node.unescaped
        # A path of prose and an address on the web are no folders here.
        next false if !written.valid_encoding? || written.match?(%r{\s|://}) || (folder == "capistrano" && !written.include?("/"))

        steps = written.split("/")
        at = steps.index { parts.include?(_1) }
        !at.nil? && leads?(steps.drop(at), paths)
      end
    end

    # Whether one of the paths can lie behind the steps of a path that a text
    # spells: `docs/images` leads to none of `docs/examples/backup.rb`.
    # @rbs steps: Array[String]
    # @rbs paths: Array[String]
    #: (Array[String], Array[String]) -> bool
    def self.leads?(steps, paths)
      plain = steps.take_while { _1.match?(/\A[\w-]+\z/) }
      plain.size < 2 || paths.any? { |path| (path.split("/").each_cons(plain.size).to_a << path.delete_suffix(".rb").split("/").last(plain.size)).include?(plain) }
    end
    private_class_method :leads?
    private_class_method :holds?

    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> bool
    def self.settings?(path, text)
      return false if path.end_with?(".rb", ".rake", ".ru") || path.start_with?("app/") || text.start_with?("#!") || !text.valid_encoding?

      lines = text.lines
      lines.any? { _1.include?("=") } && lines.all? { _1.match?(SETTING) }
    end
    private_class_method :settings?

    # @rbs text: String
    #: (String) -> bool
    def self.leaves?(text)
      result = Trees.of(text)
      return true unless result.success?

      nodes = [result.value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        return true if [Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode].any? { node.is_a?(_1) } || (node.is_a?(Prism::DefNode) && node.receiver)
        return true if node.is_a?(Prism::CallNode) && node.message_loc&.slice.to_s.match?(LEAVES)
        return true if [Prism::ConstantReadNode, Prism::GlobalVariableWriteNode, Prism::AliasMethodNode, Prism::UndefNode, Prism::SymbolNode].any? { node.is_a?(_1) } && node.slice.match?(LEAVES)
      end
      false
    end
    private_class_method :leaves?

    # The files that one tool runs together.
    #: (String) -> String
    def self.folder(path) = path.start_with?("Capfile", "config/deploy", "lib/capistrano") ? "capistrano" : path.split("/").first.to_s
    private_class_method :folder

    # Whether one of the patterns takes a file, by its path from the app's
    # root or from any folder on the way to it, as a require writes it.
    # @rbs path: String
    # @rbs patterns: Array[String]
    #: (String, Array[String]) -> bool
    def self.run?(path, patterns)
      folders = path.split("/")
      written = folders.each_index.flat_map { [folders.drop(_1).join("/"), folders.drop(_1).join("/").delete_suffix(".rb")] }
      patterns.any? do |pattern|
        wanted = pattern.gsub(%r{(?:\A|/)\.\.?(?=/)}, "").sub(%r{\A(?:\*+/|/)+}, "")
        written.any? { File.fnmatch?(wanted, _1, File::FNM_EXTGLOB | File::FNM_DOTMATCH) }
      end
    end
    private_class_method :run?

    # Whether a text spells the path of a file.
    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> bool
    def self.named?(path, text)
      # The name of a file at the root is a word that prose holds too.
      return text.match?(/["'\/]#{Regexp.escape(path.b)}\b/n) unless path.include?("/")

      text.include?(path.delete_suffix(".rb").delete_prefix("lib/").b)
    end
    private_class_method :named?
  end
end
