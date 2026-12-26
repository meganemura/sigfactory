# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # Pure: the body of a def and the result types of the calls the checker
  # found in it in, the value of a `respond_to` block that the def ends with
  # out. Action Controller's MimeResponds#respond_to returns what the block
  # of the format it chose returns, nil for a format named without a block,
  # and raises when it chooses none, so the value is the union of the arms.
  # The caller asks only where the app holds that body (Contracts.unkept).
  # It knows the parser's nodes and nothing of the checker or of files.
  # It reads only the plain form: every statement of the block that names
  # the format variable is `format.<name>`, a name of FORMATS, with no block or with a block
  # that takes no argument, and each arm ends with a call whose result the
  # checker typed, an assignment or an if of such values, a string, nil,
  # raise, or return. Anything else (a variant block, a condition around
  # an arm, an arm that ends with a local) gives nil, and the result stays
  # untyped.
  module FormatArms
    # The call that the respond_to block hands its arms to.
    MIME_RESPONDS = "::ActionController::MimeResponds#respond_to"
    # The names that register an arm: any, all, and the types Action Pack
    # and turbo-rails register. The collector answers other names too, and
    # one of them may run its block at once and on itself
    # (`format.instance_eval { html { 5 }; "t" }`), so what such a block
    # gives is no value of an arm.
    FORMATS = %i[any all html text js css ics csv vcf vtt md png jpeg gif bmp tiff svg webp mpeg mp3 ogg m4a webm mp4 otf ttf woff woff2
                 xml rss atom yaml multipart_form url_encoded_form json pdf zip gzip turbo_stream].freeze #: Array[Symbol]

    # An arm that ends with raise or fail adds no type only where the app
    # defines no method of the name (replaced), since a def of its own may
    # be what the call reaches, and it may return. A format's name counts the
    # same way: a def of it may run the block with another end.
    # @rbs body: untyped
    # @rbs results: ^([Integer, Integer, Integer, Integer]) -> [String, Array[String]]?
    # @rbs replaced: ^(Symbol) -> bool
    #: (untyped, ^([Integer, Integer, Integer, Integer]) -> [String, Array[String]]?, ^(Symbol) -> bool) -> String?
    def self.type(body, results, replaced)
      last = body
      last = last.children.last while last.is_a?(::Parser::AST::Node) && last.type == :begin
      return nil unless last.is_a?(::Parser::AST::Node) && last.type == :block

      call, params, block = last.children
      return nil unless call.type == :send && call.children[0].nil? && call.children[1] == :respond_to && call.children.size == 2
      format = block_parameter(params)
      return nil unless format

      reached = results.call(place(call))
      return nil unless reached && reached[1] == [MIME_RESPONDS]

      return nil if block.nil?
      # A break in the block, or a next or break in an arm, hands respond_to
      # or the arm a value that no arm ends with.
      return nil if jumps?(block) || rewrites?(block, format)

      statements = block.type == :begin ? block.children : [block] #: Array[untyped]

      # A statement that never names the format variable registers no arm,
      # and the block's own value is not what respond_to returns.
      arms = statements.select { names?(_1, format) }
      return nil if arms.empty?

      types = arms.map { arm(_1, format, results, replaced) }
      return nil if types.any?(&:nil?)

      join(types.flatten.uniq)
    end

    # The one plain parameter of a block. The parser's modern builder
    # writes a lone parameter as procarg0, the default one as arg.
    # @rbs params: untyped
    #: (untyped) -> Symbol?
    def self.block_parameter(params)
      return nil unless params.children.size == 1

      param = params.children[0]
      param = param.children[0] if param.type == :procarg0 && param.children[0].is_a?(::Parser::AST::Node)
      return param.children[0] if %i[arg procarg0].include?(param.type) && param.children[0].is_a?(Symbol)

      nil
    end

    # The types an arm can end with: [] when it raises.
    # @rbs node: untyped
    # @rbs format: Symbol
    # @rbs results: ^([Integer, Integer, Integer, Integer]) -> [String, Array[String]]?
    # @rbs replaced: ^(Symbol) -> bool
    #: (untyped, Symbol, ^([Integer, Integer, Integer, Integer]) -> [String, Array[String]]?, ^(Symbol) -> bool) -> Array[String]?
    def self.arm(node, format, results, replaced)
      if node.type == :send
        # An arm given a block with & runs it as written in a block.
        return nil if node.children.drop(2).any? { _1.is_a?(::Parser::AST::Node) && _1.type == :block_pass }

        return format_call?(node, format) && !replaced.call(node.children[1]) ? ["nil"] : nil
      end
      return nil unless node.type == :block && format_call?(node.children[0], format) && node.children[1].children.empty?
      return nil if replaced.call(node.children[0].children[1])

      value(node.children[2], results, replaced)
    end

    # Whether a break, next, or redo is written anywhere in the node.
    # A nested block or loop may be the jump target, which costs only
    # precision.
    # @rbs node: untyped
    #: (untyped) -> bool
    def self.jumps?(node)
      return false unless node.is_a?(::Parser::AST::Node)
      return true if %i[break next redo].include?(node.type)

      node.children.any? { jumps?(_1) }
    end

    # Whether the block gives the format's name another value, from which on
    # a call on it registers no arm.
    # @rbs node: untyped
    # @rbs format: Symbol
    #: (untyped, Symbol) -> bool
    def self.rewrites?(node, format)
      return false unless node.is_a?(::Parser::AST::Node)
      return true if %i[lvasgn arg optarg procarg0 blockarg restarg kwarg kwoptarg kwrestarg shadowarg match_var].include?(node.type) && node.children[0] == format

      node.children.any? { rewrites?(_1, format) }
    end

    # @rbs node: untyped
    # @rbs format: Symbol
    #: (untyped, Symbol) -> bool
    def self.names?(node, format)
      return false unless node.is_a?(::Parser::AST::Node)
      return true if node.type == :lvar && node.children[0] == format

      node.children.any? { names?(_1, format) }
    end

    # @rbs node: untyped
    # @rbs format: Symbol
    #: (untyped, Symbol) -> bool
    def self.format_call?(node, format)
      node.type == :send && node.children[0]&.type == :lvar && node.children[0].children[0] == format && FORMATS.include?(node.children[1])
    end

    # @rbs node: untyped
    # @rbs results: ^([Integer, Integer, Integer, Integer]) -> [String, Array[String]]?
    # @rbs replaced: ^(Symbol) -> bool
    #: (untyped, ^([Integer, Integer, Integer, Integer]) -> [String, Array[String]]?, ^(Symbol) -> bool) -> Array[String]?
    def self.value(node, results, replaced)
      node = node.children.last while node && node.type == :begin
      return ["nil"] if node.nil? || node.type == :nil
      return [] if node.type == :send && node.children[0].nil? && %i[raise fail].include?(node.children[1]) && !replaced.call(node.children[1])
      # A return leaves the def, so its value is one of the def's returns.
      return [] if node.type == :return
      # An assignment gives the value assigned. So does a call written as
      # an assignment (`x.name = v`, `x[k] = v`), whatever the writer returns.
      return value(node.children.last, results, replaced) if %i[lvasgn ivasgn].include?(node.type)
      if %i[send csend].include?(node.type) && node.location.respond_to?(:operator) && node.location.operator&.source == "="
        assigned = value(node.children.last, results, replaced)
        # `x&.name = v` gives nil where x is nil, and writes nothing.
        return node.type == :csend ? assigned&.then { (_1 + ["nil"]).uniq } : assigned
      end
      if node.type == :if
        branches = node.children.drop(1).map { value(_1, results, replaced) }
        return branches.any?(&:nil?) ? nil : branches.flatten.uniq
      end
      return ["::String"] if %i[str dstr].include?(node.type)
      return nil unless %i[send csend].include?(node.type)

      type = results.call(place(node))&.first
      return nil if type.nil? || type.include?("untyped")

      # A safe navigation call gives nil where its receiver is nil, which
      # the type of the method it reaches does not say.
      node.type == :csend ? [type, "nil"] : [type]
    end

    # @rbs node: untyped
    #: (untyped) -> [Integer, Integer, Integer, Integer]
    def self.place(node)
      range = node.location.expression
      [range.line, range.column, range.last_line, range.last_column]
    end

    # @rbs types: Array[String]
    #: (Array[String]) -> String?
    def self.join(types)
      return nil if types.empty?

      types.size == 1 ? types.first : "(#{types.join(" | ")})"
    end
  end
end
