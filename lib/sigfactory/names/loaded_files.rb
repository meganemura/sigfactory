# rbs_inline: enabled
# frozen_string_literal: true

# Which of an app's files Ruby would run although nothing in their name says
# so: `load` takes a file of any name, as `load "lib/factory.rules"` does, and
# `instance_eval(File.read(path))` runs one. The caller gives the texts and the
# names. This file knows Prism and nothing of files, Rails, or Steep.
#
# The path a load gives is not followed. It may come from a constant, a folder's
# listing, or an argument, and a reader of paths misses the next spelling. The
# text of the file answers instead: whether Ruby would run it.
#
# A file in a folder where tools write asks more: whether the app reaches it.
# It does where a text spells the file's name, or where a text runs a file
# whose name it does not spell.

require "json"
require "prism"
require "set"
require_relative "../trees"

module Sigfactory
  module LoadedFiles
    # A text of these nodes alone runs nothing: JSON and a list of words parse
    # as Ruby too.
    VALUES = [
      Prism::ProgramNode, Prism::StatementsNode, Prism::ParenthesesNode, Prism::HashNode, Prism::AssocNode, Prism::ArrayNode,
      Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode
    ].freeze #: Array[singleton(Prism::Node)]

    # What Ruby finds in JSON beyond values: a null, which is a bare name, and
    # `#{name}` in a string that quotes code.
    QUOTED = [
      Prism::CallNode, Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode, Prism::EmbeddedStatementsNode, Prism::EmbeddedVariableNode,
      Prism::InstanceVariableReadNode, Prism::ConstantReadNode
    ].freeze #: Array[singleton(Prism::Node)]

    # Whether Ruby would run the text and it does something. A report in JSON
    # can quote code, as a list of ignored warnings does; one that calls a
    # method on something, or with something, is code all the same.
    # @rbs text: String
    #: (String) -> bool
    def self.code?(text)
      parsed = Trees.of(text)
      return false unless parsed.success?

      left = [parsed.value] #: Array[Prism::Node]
      while (node = left.pop)
        quoted = QUOTED.include?(node.class) && !(node.is_a?(Prism::CallNode) && !node.variable_call?)
        return true unless VALUES.include?(node.class) || (quoted && json?(text))

        left.concat(node.compact_child_nodes)
      end
      false
    end

    # The files that tell people what to run and run nothing themselves.
    PAGES = %w[.md .markdown .rdoc .adoc .rst .html].freeze #: Array[String]

    # A program that runs Ruby it is given on its command line.
    GIVEN = /\b(?:rails|spring)[ \t]+(?:runner|r)\b|\bruby(?=[ \t])(?:[ \t]+-(?!\w*e\b)[^ \t\n]+)*[ \t]+-\w*e\b/ #: Regexp

    # The code of a job that a scheduler runs from a list of them, as Solid
    # Queue does with config/recurring.yml.
    COMMAND = /^[ \t]*(?:-[ \t]+)?["']?command["']?:/ #: Regexp
    SCHEDULE = /^[ \t]*(?:-[ \t]+)?["']?schedule["']?:/ #: Regexp

    # The Ruby that a file which is none hands to a program on a command
    # line, as a Procfile, a Makefile, and a workflow do, or to a scheduler:
    # each piece on its own line, without the quotes around it, and nothing
    # else of the text but its lines. nil where it hands on none.
    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> String?
    def self.commands(path, text)
      return if PAGES.include?(File.extname(path))

      code = +""
      at = 0 #: Integer
      places = text.match?(SCHEDULE) ? Regexp.union(GIVEN, COMMAND) : GIVEN
      while (found = places.match(text, at))
        from = found.end(0) || text.size
        code << "\n" * text[at...from].to_s.count("\n") << ";"
        key = found[0].to_s
        piece, size = key.end_with?(":") ? value(text[from..].to_s, key[/\A[ \t]*(?:-[ \t]+)?/].to_s.size) : argument(text[from..].to_s)
        code << piece
        at = from + size
        while (again = text[at..].to_s[/\A[ \t]+-e\b/])
          piece, size = argument(text[(at + again.size)..].to_s)
          code << ";" << piece
          at += again.size + size
        end
      end
      at.zero? ? nil : code
    end

    # What stands after a program's name: a quoted word, over lines, a
    # heredoc, or else the rest of the line, and how much of the text that
    # is. What follows the quoted word on its line may hold names the code
    # is given, so it stays as a comment.
    #: (String) -> [String, Integer]
    def self.argument(rest)
      line = rest[/\A[^\n]*/].to_s
      if (tag = line[/<<[-~]?\s*["']?(\w+)/, 1])
        body = rest[/\A[^\n]*\n.*?(?=^[ \t]*#{tag}\b)/m] || rest
        return ["#" + body, body.size]
      end

      opened = line.match(/\A[^"'\n]*?(\\?["'])/)
      return [line.sub(/\A(?:[ \t]+(?:-e[ \t]+|--environment[= ])\S+)+/, ""), line.size] unless opened

      quote = opened[1].to_s
      from = opened[0].to_s.size
      ended = rest.index(quote.size == 1 ? /(?<!\\)#{quote}/ : quote, from) || rest.size
      piece = rest[from...ended].to_s
      piece = piece.gsub("\\\"", "\"") if quote == "\""
      after = ended + quote.size
      tail = rest[after..].to_s[/\A[^\n]*?(?=[ \t]-e\b|\n|\z)/].to_s
      [tail.strip.empty? ? "#{piece};" : "#{piece} ##{tail}", [after + tail.size, rest.size].min]
    end
    private_class_method :argument

    # The value of a key in YAML, and how much of the text it is: its line,
    # and those below that stand deeper than the key.
    #: (String, Integer) -> [String, Integer]
    def self.value(rest, depth)
      taken = rest[/\A[^\n]*(?:\n(?:[ \t]{#{depth + 1},}[^\n]*|[ \t]*(?=\n)))*/].to_s
      piece = taken.sub(/\A([ \t]*)[|>][-+\d]*[ \t]*$/, "")
      quoted = piece.match(/\A[ \t]*(["'])(.*)\1/m)
      piece = quoted[2].to_s.gsub(quoted[1] == "'" ? "''" : "\\\"", quoted[1].to_s) if quoted
      [piece, taken.size]
    end
    private_class_method :value

    # Whether a text is a script of another language, as its first line says.
    # It says what it runs in its own words alone.
    # @rbs text: String
    #: (String) -> bool
    def self.foreign?(text) = text.start_with?("#!") && !text.lines.first.to_s.match?(/ruby|rails|rake/)

    # Whether a text is JSON, or a log with one value of JSON on each line.
    # @rbs text: String
    #: (String) -> bool
    def self.json?(text) = value?(text) || text.lines.all? { value?(_1) }

    # @rbs text: String
    #: (String) -> bool
    def self.value?(text)
      JSON.parse(text)
      true
    rescue JSON::ParserError
      false
    end
    private_class_method :value?

    # The paths whose base name one of the texts spells, or a Ruby file's name
    # as `require` takes it. It is for a folder where tools write, whose files
    # are no code of the app until the app names one.
    # @rbs paths: Array[String]
    # @rbs texts: Array[String]
    #: (Array[String], Array[String]) -> Array[String]
    def self.named(paths, texts)
      return [] if paths.empty?

      names = texts.flat_map { _1.scan(/[^\s"'`\/(){}\[\],;]+/) }.to_set
      paths.select { names.include?(File.basename(_1)) || (_1.end_with?(".rb") && names.include?(File.basename(_1, ".rb"))) }
    end

    # The methods of Ruby that run a file, and those that run a string, which
    # may be a file's. `import` is Rake's.
    RUNS = %i[require load require_relative autoload import eval instance_eval class_eval module_eval].to_set.freeze #: Set[Symbol]

    PRIVATE = %i[require load require_relative import].to_set.freeze #: Set[Symbol]
    RUN_NAMES = RUNS.to_set(&:name).freeze #: Set[String]

    # The methods by which a library takes a folder or a list of files whose
    # Ruby it runs.
    TAKES = %i[push_dir autoload_paths autoload_once_paths eager_load_paths load_path require_all definition_file_paths parse_file].to_set.freeze #: Set[Symbol]

    # The words without which a text runs no file.
    WORDS = /\b(?:#{(RUNS + TAKES).join("|")})\b/ #: Regexp

    # What builds a path out of others and keeps the end that is spelled.
    BUILDS = %i[join expand_path to_s + /].to_set.freeze #: Set[Symbol]

    # Whether a text may run a file whose name it does not spell, such as each
    # file of a folder. Where Ruby cannot read the text, as a template, the
    # word is enough.
    # @rbs text: String
    #: (String) -> bool
    def self.unspelled?(text)
      return false unless text.match?(WORDS)

      parsed = Trees.of(text)
      return true unless parsed.success?

      nodes = [parsed.value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        # A key is no name that a call sends, as in `gem "rack", require: false`.
        when Prism::AssocNode
          nodes.delete_at(nodes.rindex { _1.equal?(node.key) } || nodes.size) if node.key.is_a?(Prism::SymbolNode)
        when Prism::CallNode
          next if node.block.is_a?(Prism::BlockNode) && node.arguments.nil?
          return true if TAKES.include?(node.name)
          next unless RUNS.include?(node.name)

          # `YAML.load(text)` and `params.require(:order)` run no file: Ruby's
          # own is private, and a send of its name is a symbol.
          next if PRIVATE.include?(node.name) && !own?(node.receiver)

          path = node.arguments&.arguments&.at(node.name == :autoload ? 1 : 0)
          return true unless path && spelled?(path)
        # `method(:require)`, `send(:load, path)`, an alias
        when Prism::SymbolNode, Prism::StringNode
          return true if RUN_NAMES.include?(node.unescaped)
        end
      end
      false
    end

    # Whether the receiver of a call is one that Kernel's private methods
    # answer on.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.own?(node) = node.nil? || node.is_a?(Prism::SelfNode) || node.slice.delete_prefix("::") == "Kernel"
    private_class_method :own?

    # Whether an expression ends with a name that the text spells out.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.spelled?(node)
      case node
      when Prism::StringNode then true
      when Prism::InterpolatedStringNode
        last = node.parts.last
        last.is_a?(Prism::StringNode) && last.unescaped.include?("/")
      when Prism::ParenthesesNode
        body = node.body
        body.is_a?(Prism::StatementsNode) && body.body.size == 1 && spelled?(body.body.fetch(0))
      when Prism::CallNode
        return false unless BUILDS.include?(node.name)

        # The folder of `File.expand_path("boot", __dir__)` comes second.
        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        named = node.name == :expand_path ? given.first : given.last
        named ||= node.receiver
        return false unless named && spelled?(named)

        # A string may end in the middle of a name (`stem + ".rb"`), and
        # what joins a list is no name (`%w[a b].join("_")`).
        end_of = named.is_a?(Prism::StringNode) ? named.unescaped : "/"
        case node.name
        when :+ then end_of.include?("/") || node.receiver&.slice&.delete_prefix("::") == "Rails.root"
        when :join then !node.receiver.is_a?(Prism::ArrayNode) && end_of.match?(/[[:alnum:]]/)
        else true
        end
      else false
      end
    end
    private_class_method :spelled?
  end
end
