# frozen_string_literal: true
# rbs_inline: enabled

require "pathname"
require "prism"
require "shellwords"
require_relative "specs"
require_relative "trees"

module Sigfactory
  # Which files run ahead of the groups of a spec file, and which libraries
  # those files require, when RSpec runs that file alone. A module that one
  # spec file's require registers is not there for another file's groups,
  # and a helper's configuration counts only for a file that loads the
  # helper. It is pure: the paths of the app's Ruby files, a reader of
  # their text, and the text of `.rspec` in. It knows Prism and nothing of
  # Steep or files.
  #
  # Only what a text says for sure counts: a require at the top of a file,
  # of a literal name, or of each file of a literal pattern. A require in a
  # condition, after a line that may return, or, in the spec file itself,
  # after its first group, is left out, so a group may have less than it
  # has at run time and never more.
  class SpecLoads
    # The calls between a pattern and the each that change only the order.
    ORDERS = %i[sort sort_by to_a].to_set.freeze #: Set[Symbol]

    # @rbs @paths: Array[String]
    # @rbs @known: Set[String]
    # @rbs @read: ^(String) -> String
    # @rbs @first: Array[String]
    # @rbs @own: Hash[[String, bool], [Array[String], Array[String]]]
    # @rbs @reached: Hash[String, [Set[String], Set[String]]]

    # @rbs paths: Array[String] -- from the root
    # @rbs options: String -- the text of .rspec
    # @rbs &read: (String) -> String
    #: (Array[String], options: String) { (String) -> String } -> void
    def initialize(paths, options:, &read)
      @paths = paths
      @known = paths.to_set
      @read = read
      @first = SpecLoads.required(options)
      @own = {}
      @reached = {}
    end

    # The names .rspec has RSpec require before any spec file. RSpec runs
    # the file as ERB first, and a tag may drop or repeat the lines after
    # it, so a file with one says nothing here.
    # @rbs options: String
    #: (String) -> Array[String]
    def self.required(options)
      return [] if options.include?("<%")

      words = options.lines.reject { _1.lstrip.start_with?("#") }.flat_map { Shellwords.split(_1) }
      words.each_with_index.filter_map do |word, at|
        case word
        when "--require", "-r" then words[at + 1]
        when /\A--require=(.+)\z/, /\A-r(.+)\z/ then $1
        end
      end
    rescue ArgumentError
      []
    end

    # The files whose code runs with the groups of the spec file, with the
    # file itself.
    # @rbs path: String
    #: (String) -> Set[String]
    def files(path) = reached(path).first

    # The libraries' files that those require, by the names they give.
    # @rbs path: String
    #: (String) -> Set[String]
    def features(path) = reached(path).last

    private

    # @rbs path: String
    #: (String) -> [Set[String], Set[String]]
    def reached(path)
      @reached[path] ||= begin
        top = path.split("/").first.to_s
        files = Set[path]
        features = Set.new #: Set[String]
        queue = [] #: Array[String]
        @first.each do |name|
          held = local(name, top)
          held.empty? ? features << name : queue.concat(held.one? ? held : [])
        end
        here, named = own(path, top, spec: true)
        queue.concat(here)
        features.merge(named)
        while (file = queue.shift)
          next unless files.add?(file)

          here, named = own(file, top, spec: false)
          queue.concat(here)
          features.merge(named)
        end
        [files, features]
      end
    end

    # The app's files a file requires, and the other names it requires.
    # @rbs path: String
    # @rbs top: String -- the folder RSpec puts on the load path
    # @rbs spec: bool -- whether to stop at the file's first group
    #: (String, String, spec: bool) -> [Array[String], Array[String]]
    def own(path, top, spec:)
      @own[[path, spec]] ||= begin
        files = [] #: Array[String]
        features = [] #: Array[String]
        sure = Trees.parse(@read.call(path)).value.statements.body.take_while { !leaves?(_1) && !(spec && Specs.group?(_1)) }
        sure.each do |node|
          next unless node.is_a?(Prism::CallNode)

          if node.name == :each then files.concat(pattern(node, path))
          elsif node.receiver.nil? && node.block.nil? && (argument = only(node))
            name = argument.is_a?(Prism::StringNode) ? argument.unescaped : nil
            case node.name
            when :require_relative
              files.concat(ruby(File.join(File.dirname(path), name))) if name
            when :require
              if name && !name.start_with?("./", "../", "/")
                held = local(name, top)
                held.empty? ? features << name : files.concat(held.one? ? held : [])
              elsif (full = place(argument, path))
                files.concat(ruby(full))
              end
            end
          end
        end
        [files, features]
      end
    end

    # The app's files that a name on the load path can mean. RSpec adds
    # the folder of the specs and lib/. Which of two files loads is not
    # read, so such a name gives neither, and it is no library's.
    # @rbs name: String
    # @rbs top: String
    #: (String, String) -> Array[String]
    def local(name, top)
      [top, "lib"].uniq.flat_map { ruby("#{_1}/#{name}") }
    end

    # The app's file at a path from the root, where there is one.
    # @rbs path: String
    #: (String) -> Array[String]
    def ruby(path)
      clean = Pathname(path.end_with?(".rb") ? path : "#{path}.rb").cleanpath.to_s
      @known.include?(clean) ? [clean] : []
    end

    # The files that `Dir[...].each { |file| require file }` loads.
    # @rbs node: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> Array[String]
    def pattern(node, path)
      return [] unless requires_each?(node)

      list = unordered(node.receiver)
      return [] unless list && (argument = only(list))

      glob = case list.receiver&.slice
             when "Dir", "::Dir" then place(argument, path) if %i[[] glob].include?(list.name)
             when "Rails.root" then argument.unescaped if list.name == :glob && argument.is_a?(Prism::StringNode)
             end
      return [] unless glob

      clean = Pathname(glob).cleanpath.to_s
      @paths.select { File.fnmatch?(clean, _1, File::FNM_PATHNAME | File::FNM_EXTGLOB) }.sort
    end

    # The list a chain of calls that only order it starts from.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Prism::CallNode?
    def unordered(node)
      return unless node.is_a?(Prism::CallNode)

      ORDERS.include?(node.name) ? unordered(node.receiver) : node
    end

    # Whether an each requires each value it is given and does nothing else.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def requires_each?(node)
      return false if node.arguments

      block = node.block
      return block.expression&.slice == "method(:require)" if block.is_a?(Prism::BlockArgumentNode)
      return false unless block.is_a?(Prism::BlockNode) && (body = block.body).is_a?(Prism::StatementsNode) && body.body.one?

      call = body.body.first
      return false unless call.is_a?(Prism::CallNode) && call.name == :require && call.receiver.nil? && (value = only(call))

      given = block.parameters
      case value
      when Prism::ItLocalVariableReadNode then true
      when Prism::LocalVariableReadNode
        return value.name == :_1 if given.is_a?(Prism::NumberedParametersNode)

        first = given.is_a?(Prism::BlockParametersNode) ? given.parameters&.requireds&.first : nil
        first.is_a?(Prism::RequiredParameterNode) && first.name == value.name
      else false
      end
    end

    # The path from the root that an argument spells: a literal from the
    # folder RSpec runs in, which is the root, or one joined to Rails.root
    # or to the file's own folder.
    # @rbs node: Prism::Node
    # @rbs path: String
    #: (Prism::Node, String) -> String?
    def place(node, path)
      case node
      when Prism::StringNode then node.unescaped unless node.unescaped.start_with?("/")
      when Prism::InterpolatedStringNode
        first, second = node.parts
        body = first.is_a?(Prism::EmbeddedStatementsNode) ? first.statements&.body : nil
        base = folder(body.first, path) if body&.one? && node.parts.size == 2
        "#{base}#{second.unescaped}" if base && base != path && second.is_a?(Prism::StringNode)
      when Prism::CallNode
        arguments = node.arguments&.arguments || []
        return if node.block

        case node.receiver&.slice
        when "Rails.root"
          parts = strings(arguments)
          File.join(*parts) if node.name == :join && parts && !parts.empty?
        when "File", "::File"
          first, *rest = arguments
          if node.name == :expand_path && first.is_a?(Prism::StringNode) && rest.size == 1 && !first.unescaped.start_with?("/", "~")
            base = folder(rest.first, path)
            File.join(base, first.unescaped) if base
          elsif node.name == :join && first && (base = folder(first, path)) && base != path && (parts = strings(rest))
            File.join(base, *parts)
          end
        end
      end
    end

    # What a folder argument means: `__dir__`, or `__FILE__`, which
    # File.expand_path takes as a folder too.
    # @rbs node: Prism::Node?
    # @rbs path: String
    #: (Prism::Node?, String) -> String?
    def folder(node, path)
      return path if node.is_a?(Prism::SourceFileNode)

      File.dirname(path) if node && ["__dir__", "File.dirname(__FILE__)"].include?(node.slice)
    end

    # @rbs nodes: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[String]?
    def strings(nodes)
      found = nodes.filter_map { _1.unescaped if _1.is_a?(Prism::StringNode) }
      found if found.size == nodes.size
    end

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Prism::Node?
    def only(call)
      arguments = call.arguments&.arguments || []
      arguments.first if arguments.one?
    end

    # Whether the statement may end the file before its last line.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def leaves?(node)
      case node
      when Prism::ReturnNode then true
      when Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::CallNode then false
      else node.compact_child_nodes.any? { leaves?(_1) }
      end
    end
  end
end
