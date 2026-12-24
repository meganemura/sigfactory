# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "run_patterns"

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
  # It knows Prism and nothing of files, Rails, or Steep.
  module ToolFiles
    # A line of a file of settings: a key and a plain word, a section, a
    # comment, or nothing.
    SETTING = /\A\s*(?:[\w.@\/:-]+\s*=\s*[\w.@\/:,+-]*|\[[\w .:"\/-]+\]|[#;].*)?\s*\z/ #: Regexp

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

    # @rbs texts: Hash[String, String]
    # @rbs lock: String? -- the text of the lock beside the Gemfile
    #: (Hash[String, String], ?lock: String?) -> Set[String]
    def self.of(texts, lock: nil)
      gems = lock.to_s.scan(%r{^PATH\n  remote: (?:\./)?vendor/\S+$}).map { "#{_1.to_s.split(" ").last.to_s.delete_prefix("./")}/" }
      found = texts.keys.select { |path| gems.any? { path.start_with?(_1) } || settings?(path, texts.fetch(path)) || (path.match?(GEMFILE) && !leaves?(texts.fetch(path))) }.to_set
      placed = texts.keys.select { |path| !found.include?(path) && (path.match?(PLACES) || (!path.include?("/") && !path.match?(GEMFILE) && !path.match?(LOOKED_FOR) && !texts.fetch(path).start_with?("#!"))) }
      return found if placed.empty?

      others = texts.except(*placed, *found.to_a).values
      runs = others.flat_map { RunPatterns.of(_1) }.uniq
      # An autoloader reads a file of lib/ for the constant of its name.
      apart = placed.none? { _1.start_with?("lib/") && texts.fetch(_1).b.match?(/^\s*(?:class|module)\s+(?:::)?Capistrano\b/n) }
      # A text that starts the app, or that another one names, may hand the
      # rest of its folder on, and a list of the folder's files gives all.
      placed.group_by { folder(_1) }.each do |folder, paths|
        next if (folder == "capistrano" && !apart) || paths.any? { texts.fetch(_1).b.match?(STARTS) } || paths.any? { |path| run?(path, runs) || others.any? { named?(path, _1.b) } }

        found.merge(paths)
      end
      found
    end

    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> bool
    def self.settings?(path, text)
      return false if path.end_with?(".rb", ".rake", ".ru") || !text.valid_encoding?

      lines = text.lines
      lines.any? { _1.include?("=") } && lines.all? { _1.match?(SETTING) }
    end
    private_class_method :settings?

    # @rbs text: String
    #: (String) -> bool
    def self.leaves?(text)
      result = Prism.parse(text)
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
