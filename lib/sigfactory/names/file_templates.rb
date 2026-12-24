# frozen_string_literal: true
# rbs_inline: enabled

require "pathname"
require "prism"
require "set"
require_relative "app_paths"
require_relative "../closed_world"
require_relative "list_prepends"

module Sigfactory
  # Tells a template that a file of the app holds from one that may hold any
  # code:
  #
  #     YAML.safe_load(ERB.new(File.read("config/shop.yml")).result)
  #
  # A template's result runs its text as Ruby, so the readers that ask what
  # the app may replace take each one for a definition of every name. Here
  # the text is there to read. Where its tags define nothing, write nothing
  # but locals, and run no code by a name or a string that they compute, the
  # call does no more than make a string, and those readers get it as one:
  # `String(File.read("config/shop.yml")).to_s`. Whatever it calls stands
  # in the file, which other_texts gives them too.
  #
  # The path must be settled by the text (AppPaths), directly, by a local
  # that one statement writes, or by a constant that the texts write once.
  # A local that an `if` gives one path or another stands for both, and a tag
  # may run a second template that is settled the same way:
  # `<%= ERB.new(File.read(path)).result %>`.
  #
  # YAML with no tag is no file that other_texts gives, so a `.yml` that is
  # not there holds no code. A template from anywhere else stays.
  #
  # It is pure: texts in, texts out, each place where it was. It knows Prism
  # and nothing of Steep or files.
  class FileTemplates
    HINT = /\bERB\s*\.\s*new\b/ #: Regexp

    # The calls that run a template, each with the word that stands for it.
    RUNS = %i[result result_with_hash].freeze #: Array[Symbol]

    # What a file is read with.
    READERS = %w[File IO].freeze #: Array[String]
    READS = %i[read binread].freeze #: Array[Symbol]

    TAG = /<%(%|#|[-=]*)(.*?)[-=]?%>/m #: Regexp

    # The folders whose files other_texts gives only where a text names them.
    WRITTEN = %w[node_modules tmp log coverage sig vendor storage public].freeze #: Array[String]

    # What may give IO another method.
    OPENS_IO = /\bIO\s*\.\s*(?:define_|singleton_class|class_|module_|instance_|extend\b|prepend\b|include\b|alias_|send\b|__send__\b|public_send\b)|<<\s*(?:::)?IO\b/ #: Regexp

    # The calls of a tag that may define a method, change an object unseen,
    # or run a method or code that the tag does not spell.
    HEAVY = (ClosedWorld::SENDS + ClosedWorld::TRIES + ClosedWorld::METHOD_OBJECTS + ClosedWorld::STRING_EVALS + ClosedWorld::MIXERS +
             %i[instance_exec class_exec module_exec define_method define_singleton_method alias_method attr attr_reader attr_writer attr_accessor delegate remove_method
                undef_method instance_variable_set class_variable_set const_set remove_const local_variable_set binding load require require_relative eval new_eval tap
                then yield_self singleton_class refine using to_proc result run]).to_set.freeze #: Set[Symbol]

    # The nodes of a tag that define or that write what outlives it.
    CHANGES = [
      Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::AliasMethodNode, Prism::AliasGlobalVariableNode, Prism::UndefNode,
      Prism::XStringNode, Prism::InterpolatedXStringNode, Prism::BlockArgumentNode, Prism::LambdaNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::YieldNode
    ].freeze #: Array[Class]
    WRITES = /(?:Write|Target)Node\z/ #: Regexp

    # @rbs @texts: Hash[String, String]
    # @rbs @read: [Set[String], Hash[Symbol, [String, Prism::Node]?]]?

    # Takes every text of the app, since any may define a name or write a
    # constant.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def initialize(texts)
      @texts = texts
    end

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def plain(texts)
      held = texts.select { |_, text| text.valid_encoding? && text.match?(HINT) }
      changed = held.to_h { |path, text| [path, plain_text(path, text)] }
      changed.all? { |path, text| text.equal?(texts[path]) } ? texts : texts.merge(changed)
    end

    private

    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> String
    def plain_text(path, text)
      result = Prism.parse(text)
      return text unless result.success?

      edits = [] #: Array[[Prism::Location, String]]
      nodes = [[result.value, result.value]] #: Array[[Prism::Node, Prism::Node]]
      nodes.each do |node, scope|
        scope = node if node.is_a?(Prism::DefNode)
        edits.concat(edits(node, scope, path, result.value)) if node.is_a?(Prism::CallNode)
        node.compact_child_nodes.each { nodes << [_1, scope] }
      end
      return text if edits.empty?

      # The offsets are bytes.
      bytes = text.b
      edits.uniq { |at, _| at.start_offset }.sort_by { |at, _| -at.start_offset }.each { |at, word| bytes[at.start_offset...at.end_offset] = word.rjust(at.length) }
      out = bytes.force_encoding(text.encoding)
      Prism.parse(out).success? ? out : text
    end

    # The words to write for the call and the template that it runs.
    # @rbs call: Prism::CallNode
    # @rbs scope: Prism::Node
    # @rbs path: String
    # @rbs program: Prism::Node
    #: (Prism::CallNode, Prism::Node, String, Prism::Node) -> Array[[Prism::Location, String]]
    def edits(call, scope, path, program)
      made = settled(call, scope, path, program)
      return [] unless made && (at = call.message_loc)

      name = made.message_loc
      from = made.receiver&.location
      return [] unless name && from && from.start_line == name.end_line

      # Spaces fill what is left in front of the words.
      [[at, "to_s"], [from.join(name), "String"]]
    end

    # The call that makes the template, where the texts hold every file that
    # it may be made of, and none of them leaves anything behind. above names
    # the files whose tags are being read, since one may run itself.
    # @rbs call: Prism::CallNode
    # @rbs scope: Prism::Node
    # @rbs path: String
    # @rbs program: Prism::Node
    # @rbs above: Array[String]
    #: (Prism::CallNode, Prism::Node, String, Prism::Node, ?above: Array[String]) -> Prism::CallNode?
    def settled(call, scope, path, program, above: [])
      return unless RUNS.include?(call.name) && call.block.nil? && !call.safe_navigation?

      made = call.receiver
      if made.is_a?(Prism::LocalVariableReadNode)
        held = made
        made = written(held.name, scope)
        # The template goes to nothing but runs, or another call may change it.
        return unless made && reads(held.name, scope).all? { |each| RUNS.include?(each&.name) }
      end
      return unless made.is_a?(Prism::CallNode) && template?(made)

      # A template that runs on a binding may write the locals around it.
      apart = call.name != :result || call.arguments.nil?
      files = files_of(made.arguments&.arguments&.first, scope, path, program)
      made if files&.all? { |file| !above.include?(file) && (text = text_of(file)) && quiet?(text, file, apart:, above: [*above, file]) }
    end

    # `ERB.new(text)`, with options that are literals.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def template?(call)
      given = call.arguments&.arguments || []
      options = given.drop(1).flat_map { |each| each.is_a?(Prism::KeywordHashNode) ? each.elements.map { (_1.value if _1.is_a?(Prism::AssocNode)) } : [each] }
      call.name == :new && call.block.nil? && %w[ERB ::ERB].include?(call.receiver&.slice) && given.any? && !own?("ERB") &&
        # In the mode "%", a line that starts with one is code too.
        options.all? { |each| each.is_a?(Prism::NilNode) || (each.is_a?(Prism::StringNode) && !each.unescaped.include?("%")) }
    end

    # The files that a node may read, nil where the text does not say.
    # @rbs node: Prism::Node?
    # @rbs scope: Prism::Node
    # @rbs path: String
    # @rbs program: Prism::Node
    #: (Prism::Node?, Prism::Node, String, Prism::Node) -> Array[String]?
    def files_of(node, scope, path, program)
      node = kept(node.name, scope) if node.is_a?(Prism::LocalVariableReadNode)
      file(node, scope, path, program) if node.is_a?(Prism::CallNode)
    end

    # The text of a file, empty for YAML with no tag, and nil where no text
    # says it.
    # @rbs file: String
    #: (String) -> String?
    def text_of(file)
      return if WRITTEN.include?(file.split("/").first)

      @texts[file] || ("" if file.end_with?(".yml", ".yaml"))
    end

    # The files of the app, one of which a call reads whole:
    # `File.read(path)`, or `path.read`.
    # @rbs call: Prism::CallNode
    # @rbs scope: Prism::Node
    # @rbs path: String
    # @rbs program: Prism::Node
    #: (Prism::CallNode, Prism::Node, String, Prism::Node) -> Array[String]?
    def file(call, scope, path, program)
      return unless READS.include?(call.name) && call.block.nil? && !call.safe_navigation?

      receiver = call.receiver
      name = receiver&.slice.to_s.delete_prefix("::")
      given = call.arguments&.arguments || []
      if READERS.include?(name)
        # Options, as `encoding: "UTF-8"`, change no path.
        return if own?(name) || given.empty? || !given.drop(1).all?(Prism::KeywordHashNode)

        placed(given.first, scope, path, program)
      elsif given.all?(Prism::KeywordHashNode)
        placed(receiver, scope, path, program) unless receiver.is_a?(Prism::StringNode)
      end
    end

    # The paths from the app's root that a value may give, nil where one is
    # not shown. A path in a string alone starts where the app does, as a load
    # of one is read.
    # @rbs value: Prism::Node?
    # @rbs scope: Prism::Node
    # @rbs path: String
    # @rbs program: Prism::Node
    #: (Prism::Node?, Prism::Node, String, Prism::Node) -> Array[String]?
    def placed(value, scope, path, program)
      value = kept(value.name, scope) if value.is_a?(Prism::LocalVariableReadNode)
      # The locals around a constant's value stand in another text.
      away = value.is_a?(Prism::ConstantReadNode)
      path, value = constant(value.name) || [path, nil] if value.is_a?(Prism::ConstantReadNode)
      paths = AppPaths.new(path, program, linked: true, own: ->(name) { own?(name) }, locals: ->(name) { away ? [] : [kept(name, scope)].compact }, gems: ->(name) { gem_folder(name) })
      found = ends(value).map do |each|
        if each.is_a?(Prism::StringNode) then clean(each.unescaped)
        elsif each.is_a?(Prism::CallNode) then paths.placed(each)
        end
      end
      found.compact if found.none?(&:nil?)
    end

    # The values that a value may be: the ends of an `if` with an `else`.
    #: (Prism::Node?) -> Array[Prism::Node?]
    def ends(value)
      return [value] unless value.is_a?(Prism::IfNode) || value.is_a?(Prism::UnlessNode)

      other = value.is_a?(Prism::IfNode) ? value.subsequent : value.else_clause
      last = value.statements&.body&.last
      rest = other.is_a?(Prism::ElseNode) ? ends(other.statements&.body&.last) : ends(other)
      [*ends(last), *rest]
    end

    # The folder in the app that holds the specification of a gem.
    #: (String) -> String?
    def gem_folder(name)
      found = @texts.keys.select { File.basename(_1) == "#{name}.gemspec" }
      File.dirname(found.first.to_s) if found.one?
    end

    # The value of a constant that the texts write once, with its file.
    # @rbs name: Symbol
    #: (Symbol) -> [String, Prism::Node]?
    def constant(name)
      read.last[name]
    end

    # The names that the texts define (AppPaths), and the value of each
    # constant that they write once, nil for one that they write again.
    #: () -> [Set[String], Hash[Symbol, [String, Prism::Node]?]]
    def read
      @read ||= begin
        trees = @texts.filter_map { |path, text| [path, Prism.parse(text).value] if text.valid_encoding? } #: Array[[String, Prism::Node]]
        found = {} #: Hash[Symbol, [String, Prism::Node]?]
        trees.each do |path, tree|
          nodes = [tree] #: Array[Prism::Node]
          nodes.each do |node|
            nodes.concat(node.compact_child_nodes)
            case node
            when Prism::ConstantWriteNode then found[node.name] = found.key?(node.name) ? nil : [path, node.value]
            when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
              (each = node.target.name) && found[each] = nil
            when Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode then found[node.name] = nil
            when Prism::ConstantPathTargetNode then (each = node.name) && found[each] = nil
            when Prism::CallNode
              next unless %i[const_set remove_const stub_const].include?(node.name)

              (node.arguments&.arguments || []).each { |each| found[each.unescaped.split("::").last.to_s.to_sym] = nil if each.is_a?(Prism::SymbolNode) || each.is_a?(Prism::StringNode) }
            end
          end
        end
        own = AppPaths.defined(trees.map(&:last))
        own << "IO" if @texts.any? { |_, text| text.b.match?(OPENS_IO) }
        [own, found]
      end
    end

    # Whether the tags of a template define nothing and leave nothing behind.
    # apart says that it runs apart from the locals of the code around.
    # @rbs text: String
    # @rbs path: String
    # @rbs apart: bool
    # @rbs above: Array[String]
    #: (String, String, apart: bool, above: Array[String]) -> bool
    def quiet?(text, path, apart:, above:)
      code = text.scan(TAG).filter_map { |mark, code| code unless %w[# %].include?(mark) }
      result = Prism.parse("def template\n#{code.join("\n")}\nend")
      return false unless result.success?

      program = result.value
      scope = (_ = program).statements.body.first #: Prism::DefNode
      nodes = [scope.body].compact #: Array[Prism::Node]
      nodes.none? do |node|
        nodes.concat(node.compact_child_nodes)
        # `__dir__` is the template's folder where the caller named its file,
        # and the folder that the process runs in where it did not.
        next if node.is_a?(Prism::CallNode) && [path, File.basename(path)].all? { settled(node, scope, _1, program, above:) }

        CHANGES.any? { node.is_a?(_1) } || (node.class.name.to_s.match?(WRITES) && !(apart && local?(node))) ||
          (node.is_a?(Prism::CallNode) && (HEAVY.include?(node.name) || node.attribute_write? || node.name == :[]=))
      end
    end

    # Whether a write is one of a local of the template.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def local?(node)
      [Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
       Prism::MultiWriteNode, Prism::MultiTargetNode].any? { node.is_a?(_1) }
    end

    # The value of a local that one statement of the scope writes, and
    # nothing else.
    # @rbs name: Symbol
    # @rbs scope: Prism::Node
    #: (Symbol, Prism::Node) -> Prism::Node?
    def written(name, scope)
      writes = ListPrepends.given(scope, name)
      write = writes.first
      return unless writes.one? && write.is_a?(Prism::LocalVariableWriteNode)

      nodes = [scope] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      write.value if nodes.none? { _1.is_a?(Prism::CallNode) && %i[binding local_variable_set].include?(_1.name) && !(_1.name == :binding && _1.receiver.nil?) }
    end

    # The same for a string or a path, which a call may change in place: each
    # read of the local is handed to a class that only reads it, or asked
    # for what changes nothing.
    # @rbs name: Symbol
    # @rbs scope: Prism::Node
    #: (Symbol, Prism::Node) -> Prism::Node?
    def kept(name, scope)
      value = written(name, scope) or return
      nodes = [[scope, nil]] #: Array[[Prism::Node, Prism::CallNode?]]
      nodes.each do |node, call|
        node.compact_child_nodes.each do |child|
          if child.is_a?(Prism::LocalVariableReadNode) && child.name == name
            asked = node.is_a?(Prism::CallNode) && child.equal?(node.receiver) && KEEPS.include?(node.name)
            given = node.is_a?(Prism::ArgumentsNode) && call && (TAKERS.include?(call.receiver&.slice) || (call.name == :join && call.receiver))
            return unless asked || given || node.is_a?(Prism::EmbeddedStatementsNode)
          end
          nodes << [child, node.is_a?(Prism::CallNode) ? node : nil]
        end
      end
      value
    end

    # The classes that read a path or a text they are given.
    TAKERS = %w[File ::File IO ::IO Pathname ::Pathname ERB ::ERB].freeze #: Array[String]

    # What leaves a string or a path as it is.
    KEEPS = %i[read join to_s to_path exist? file? readable? basename dirname extname end_with? start_with? include? empty? == != + / sub gsub].freeze #: Array[Symbol]

    # A path from the app's root with no way back in it, nil for one that
    # leaves the root or starts elsewhere.
    # @rbs path: String
    #: (String) -> String?
    def clean(path)
      return if path.start_with?("/", "~") || path.include?("\0")

      plain = Pathname(path).cleanpath.to_s
      plain unless plain == ".." || plain.start_with?("../")
    end

    # The call that each read of a local is the receiver of, nil for any
    # other read.
    # @rbs name: Symbol
    # @rbs scope: Prism::Node
    #: (Symbol, Prism::Node) -> Array[Prism::CallNode?]
    def reads(name, scope)
      found = [] #: Array[Prism::CallNode?]
      nodes = [scope] #: Array[Prism::Node]
      nodes.each do |node|
        node.compact_child_nodes.each do |child|
          found << (node.is_a?(Prism::CallNode) && child.equal?(node.receiver) ? node : nil) if child.is_a?(Prism::LocalVariableReadNode) && child.name == name
          nodes << child
        end
      end
      found
    end

    # Whether a text may define a method or a constant of the name.
    # @rbs name: String
    #: (String) -> bool
    def own?(name) = read.first.include?(name)
  end
end
