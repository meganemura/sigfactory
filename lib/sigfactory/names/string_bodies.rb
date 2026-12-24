# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../closed_world"
require_relative "../parameters"

module Sigfactory
  # A string that a class runs as its own body, written as the block that does
  # the same:
  #
  #     class PlainFormBuilder < ActionView::Helpers::FormBuilder
  #       %i[text_field email_field].each do |field|
  #         class_eval <<~RUBY, __FILE__, __LINE__ + 1
  #           def #{field}(name, options = {})
  #             super(name, options.reverse_merge(class: "plain"))
  #           end
  #         RUBY
  #       end
  #     end
  #
  # reads as `class_eval { define_method("#{field}") do |name, options = {}|`.
  # A string with a value in it may hold any code, such as `def Order.total`,
  # so the readers that ask what the app may replace must take it for a
  # definition of every name. But a class body has run by the time the app has
  # booted, and Ruby says which class each method made on these lines belongs
  # to (Facts#evaluations). Where that is the class around the string alone,
  # the readers get the block, and take from it what they take from any other
  # define_method with a name the text does not give.
  #
  # A string in a def or a lambda stays, since it may run again with another
  # value, and so does one with a value anywhere but in a name.
  #
  # It is pure: texts and places in, texts out, each line where it was. It
  # knows Prism and nothing of Steep, files, or Rails.
  class StringBodies
    HINT = /\b(?:class_eval|module_eval)\b.*<</ #: Regexp

    RUNNERS = %i[class_eval module_eval].freeze #: Array[Symbol]

    # A slot of the string is this word until its place in the code is known.
    SLOT = /sigfactory_slot_(\d+)_/ #: Regexp

    # The nodes whose code runs later, or on another object.
    LATER = [Prism::DefNode, Prism::LambdaNode, Prism::SingletonClassNode].freeze #: Array[Class]

    # A change of a text: the bytes from start to stop become text.
    Edit = Data.define(
      :start, #: Integer
      :stop, #: Integer
      :text #: String
    )

    # @rbs @made: Hash[String, Array[String]]

    # Takes the classes that hold the methods each string made, by the place
    # the string opens at.
    # @rbs made: Hash[String, Array[String]]
    #: (Hash[String, Array[String]]) -> void
    def initialize(made)
      @made = made
    end

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def plain(texts)
      return texts if @made.empty?

      changed = rewritten(texts).transform_values(&:first)
      changed.empty? ? texts : texts.merge(changed)
    end

    # The code of the strings alone, by a name for them, each line where it
    # was, in the class that runs it. The checker reads no string, so of a
    # file that it checks, what this code calls is known as little as in a
    # file that the check leaves out.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def apart(texts) = @made.empty? ? {} : rewritten(texts).to_h { |path, (_, alone)| ["the string in #{path}", alone] }

    private

    # Each text that changes, as it reads then and as the code of its strings.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, [String, String]]
    def rewritten(texts)
      @made.keys.map { _1.rpartition(":").first }.uniq.filter_map do |path|
        text = texts[path]
        found = written(path, text) if text&.valid_encoding? && text.match?(HINT)
        [path, found] if found
      end.to_h
    end

    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> [String, String]?
    def written(path, text)
      result = Prism.parse(text)
      return unless result.success?

      alone = +""
      edits = strings(result.value, [], result.value.locals).filter_map do |call, owner, locals|
        made = @made["#{path}:#{call.location.start_line}"]
        next unless made && !made.empty? && made.all? { [owner, "#{owner}."].include?(_1) }

        edited = block(call, text, locals) or next
        code = edited.last or next
        alone << ("\n" * (text.byteslice(0...code.start).to_s.count("\n") - alone.count("\n") - 1)) << "#{owner}.class_eval {\n" << code.text
        edited
      end.flatten
      return if edits.empty?

      bytes = text.b
      edits.sort_by { -_1.start }.each { bytes[_1.start...(_1.stop)] = _1.text.b }
      out = bytes.force_encoding(text.encoding)
      [out, alone] if Prism.parse(out).success?
    end

    # The calls that run a string in a class body as the class is read, each
    # with the class and the locals that the string could see.
    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs locals: Array[Symbol]
    #: (Prism::Node, Array[String], Array[Symbol]) -> Array[[Prism::CallNode, String, Array[Symbol]]]
    def strings(node, nesting, locals)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        name = node.constant_path.slice
        nesting = name.start_with?("::") ? [name.delete_prefix("::")] : nesting + [name]
        locals = node.locals
      when Prism::BlockNode then locals += node.locals
      when Prism::CallNode
        return [] if node.block.is_a?(Prism::BlockNode) && !Parameters::ITERATORS.include?(node.name.to_s)
        return [[node, nesting.join("::"), locals]] if RUNNERS.include?(node.name) && !nesting.empty? && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
      end
      return [] if LATER.any? { node.is_a?(_1) }

      node.compact_child_nodes.flat_map { strings(_1, nesting, locals) }
    end

    # The edits that make the call one with a block, or nil where the string
    # is no heredoc that stands alone on its line, or holds what a block
    # would do another way.
    # @rbs call: Prism::CallNode
    # @rbs text: String
    # @rbs locals: Array[Symbol]
    #: (Prism::CallNode, String, Array[Symbol]) -> Array[Edit]?
    def block(call, text, locals)
      string, *rest = call.arguments&.arguments || []
      return unless string.is_a?(Prism::InterpolatedStringNode) && call.block.nil?
      return unless rest.empty? || (rest.size == 2 && rest[0].is_a?(Prism::SourceFileNode) && rest[1]&.slice&.match?(/\A__LINE__(?:\s*\+\s*\d+)?\z/))

      opening = string.opening_loc
      closing = string.closing_loc
      return unless opening&.slice&.start_with?("<<") && closing

      from = text.b.index("\n".b, call.location.end_offset)&.succ or return
      after = text.byteslice(call.location.end_offset...from).to_s
      return unless after.match?(/\A[ \t]*(?:#.*)?\r?\n\z/)

      code = code(string, text.byteslice(from...closing.start_offset).to_s, from, locals) or return
      name = call.message_loc or return
      [Edit.new(start: name.end_offset, stop: call.location.end_offset, text: " {"),
       Edit.new(start: from, stop: closing.end_offset, text: "#{code}}\n")]
    end

    # The code of the string as a block holds it, or nil.
    # @rbs string: Prism::InterpolatedStringNode
    # @rbs written: String
    # @rbs from: Integer
    # @rbs locals: Array[Symbol]
    #: (Prism::InterpolatedStringNode, String, Integer, Array[Symbol]) -> String?
    def code(string, written, from, locals)
      slots = [] #: Array[Prism::Node]
      bytes = written.b
      string.parts.grep_v(Prism::StringNode).sort_by { _1.location.start_offset }.each { slots << _1 }
      slots.each_with_index.reverse_each do |slot, at|
        return unless slot.is_a?(Prism::EmbeddedStatementsNode) && !slot.slice.include?("\n")

        bytes[(slot.location.start_offset - from)...(slot.location.end_offset - from)] = "sigfactory_slot_#{at}_"
      end
      source = bytes.force_encoding(written.encoding)
      # An escape says something else in a string than in code.
      return if source.include?("\\")

      result = Prism.parse(source)
      return unless result.success?

      values = slots.map { _1.slice.delete_prefix("\#{").delete_suffix("}").strip }
      edits = [] #: Array[Edit]
      return unless (_ = result.value).statements.body.all? { |each| moved(each, values, slots, locals, edits) }

      out = source.b
      edits.sort_by { -_1.start }.each { out[_1.start...(_1.stop)] = _1.text.b }
      out = out.force_encoding(written.encoding)
      out unless out.match?(SLOT)
    end

    # Whether a node of the string does in the block what it did in the
    # string, with an edit for each slot in it.
    # @rbs node: Prism::Node
    # @rbs values: Array[String]
    # @rbs slots: Array[Prism::Node]
    # @rbs locals: Array[Symbol]
    # @rbs edits: Array[Edit]
    #: (Prism::Node, Array[String], Array[Prism::Node], Array[Symbol], Array[Edit]) -> bool
    def moved(node, values, slots, locals, edits)
      # A name that the string cannot see is a local for the block.
      return false if node.is_a?(Prism::CallNode) && node.variable_call? && locals.include?(node.name)

      case node
      when Prism::DefNode
        return false unless defined(node, values, edits)
        # What a slot reads must not be a parameter of the def.
        return false if (node.locals & locals).any? && slots.any? { |slot| reads(slot).intersect?(node.locals) }
      when Prism::SymbolNode
        if node.unescaped.match?(SLOT)
          opening = node.opening_loc&.slice
          return false unless [":", ":\""].include?(opening)

          edits << Edit.new(start: node.location.start_offset, stop: node.location.end_offset, text: ":\"#{filled(node.unescaped, values)}\"")
        end
      when Prism::StringNode
        if node.unescaped.match?(SLOT)
          return false unless ["\"", "'"].include?(node.opening_loc&.slice) && !node.unescaped.include?("\"")

          edits << Edit.new(start: node.location.start_offset, stop: node.location.end_offset, text: "\"#{filled(node.unescaped, values)}\"")
        end
      when Prism::CallNode
        if node.name.match?(SLOT)
          return false unless sent(node, values, edits)
        end
      when Prism::InstanceVariableReadNode
        edits << Edit.new(start: node.location.start_offset, stop: node.location.end_offset, text: "instance_variable_get(\"#{filled(node.name.name, values)}\")") if node.name.match?(SLOT)
      when Prism::InstanceVariableWriteNode
        if node.name.match?(SLOT)
          edits << Edit.new(start: node.location.start_offset, stop: node.value.location.start_offset, text: "instance_variable_set(\"#{filled(node.name.name, values)}\", ")
          edits << Edit.new(start: node.location.end_offset, stop: node.location.end_offset, text: ")")
        end
      when Prism::InstanceVariableOrWriteNode
        if node.name.match?(SLOT)
          name = filled(node.name.name, values)
          edits << Edit.new(start: node.location.start_offset, stop: node.value.location.start_offset, text: "(instance_variable_get(\"#{name}\") || instance_variable_set(\"#{name}\", ")
          edits << Edit.new(start: node.location.end_offset, stop: node.location.end_offset, text: "))")
        end
      when Prism::YieldNode, Prism::ForwardingSuperNode, Prism::AliasMethodNode, Prism::UndefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SourceLineNode
        return false
      end
      node.compact_child_nodes.all? { moved(_1, values, slots, locals, edits) }
    end

    # Writes a def whose name holds a slot as a define_method.
    # @rbs node: Prism::DefNode
    # @rbs values: Array[String]
    # @rbs edits: Array[Edit]
    #: (Prism::DefNode, Array[String], Array[Edit]) -> bool
    def defined(node, values, edits)
      return true unless node.name.match?(SLOT)
      return false unless node.end_keyword_loc && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))

      given = node.parameters
      return false if given && (given.slice.include?("|") || given.keyword_rest.is_a?(Prism::ForwardingParameterNode) || node.lparen_loc.nil?)
      return false if given && [given.rest, given.keyword_rest, given.block].compact.any? { |each| !each.respond_to?(:name) || (_ = each).name.nil? }

      head = node.receiver ? "define_singleton_method" : "define_method"
      # In `private def #{name}`, the block would go to private.
      within = node.location.start_line_slice.match?(/\S/)
      head = "(#{head}" if within
      stop = (node.rparen_loc || node.name_loc).end_offset
      edits << Edit.new(start: node.location.start_offset, stop: given ? given.location.start_offset : stop, text: "#{head}(#{named(node.name.name, values)}) do#{" |" if given}")
      edits << Edit.new(start: given.location.end_offset, stop:, text: "|") if given
      edits << Edit.new(start: node.location.end_offset, stop: node.location.end_offset, text: ")") if within
      true
    end

    # Writes a call whose name holds a slot as a send of it. A slot alone may
    # hold any code, such as a constant or two calls.
    # @rbs node: Prism::CallNode
    # @rbs values: Array[String]
    # @rbs edits: Array[Edit]
    #: (Prism::CallNode, Array[String], Array[Edit]) -> bool
    def sent(node, values, edits)
      at = node.message_loc or return false
      return false if node.attribute_write? || node.variable_call? && at.slice.match?(/\A#{SLOT}\z/)

      name = "\"#{filled(node.name.name, values)}\""
      arguments = node.arguments
      open = node.opening_loc
      if arguments || open
        stop = arguments ? arguments.location.start_offset : (open || at).end_offset
        edits << Edit.new(start: at.start_offset, stop:, text: "send(#{name}#{", " if arguments}")
        edits << Edit.new(start: arguments.location.end_offset, stop: arguments.location.end_offset, text: ")") if arguments && open.nil?
      else
        edits << Edit.new(start: at.start_offset, stop: at.end_offset, text: "send(#{name})")
      end
      true
    end

    # The name of a method, as the value that gives all of it or a string.
    # @rbs text: String
    # @rbs values: Array[String]
    #: (String, Array[String]) -> String
    def named(text, values)
      whole = text[/\A#{SLOT}\z/, 1]
      whole ? values.fetch(whole.to_i) : "\"#{filled(text, values)}\""
    end

    # @rbs text: String
    # @rbs values: Array[String]
    #: (String, Array[String]) -> String
    def filled(text, values) = text.gsub(SLOT) { "\#{#{values.fetch($1.to_i)}}" }

    # The locals that a slot reads.
    # @rbs slot: Prism::Node
    #: (Prism::Node) -> Array[Symbol]
    def reads(slot)
      own = slot.is_a?(Prism::LocalVariableReadNode) ? [slot.name] : [] #: Array[Symbol]
      own + slot.compact_child_nodes.flat_map { reads(_1) }
    end
  end
end
