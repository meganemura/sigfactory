# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "facts"
require_relative "library_calls"
require_relative "redefined"
require_relative "trees"

module Sigfactory
  # The methods that a macro of the app's own makes, written out as defs.
  #
  #   def has_text(name)
  #     class_eval <<~CODE, __FILE__, __LINE__ + 1
  #       def #{name} = text_#{name} || build_text_#{name}
  #     CODE
  #   end
  #
  #   class Page
  #     has_text :body
  #   end
  #
  # No def of `Page#body` is in the text, so the checker reads none. This
  # gives the text of the same program with the macro run by hand: the defs
  # stand behind the call, on its line, with the call's own symbols in them,
  # and the macro makes them no more. Every line stays where it was.
  #
  # The two programs do the same only where the texts show every call of
  # the macro (Redefined.macro_calls), each call stands in a class body and
  # gives a symbol for each parameter that the code reads, and Ruby's own
  # method object says of every method written here that it was made on
  # those lines. A library may run the macro again with another symbol, by a
  # name that it computes (LibraryCalls). That leaves the methods as they
  # are where the name of each def holds every parameter that its code reads,
  # as above, and counts everywhere else. A macro for which one of these
  # fails stays as it is, and so do its calls.
  #
  # The tests are no callers, as for HelperSelf: a macro makes the methods of
  # the app when the app loads, and no request runs a test.
  #
  # It is pure: texts and places in, texts out. It knows Prism and nothing
  # of Steep, files, or Rails.
  module WrittenOut
    # The calls that run a string as the body of the class.
    EVALS = %i[class_eval module_eval].freeze #: Array[Symbol]
    # The calls that send a name.
    SENDS = %i[send __send__ public_send].freeze #: Array[Symbol]
    # A name that code can call as it is written.
    CALLABLE = /\A[a-z_]\w*[?!]?\z/ #: Regexp
    # A name that a def can have here.
    DEFINABLE = /\A[a-z_]\w*[?!=]?\z/ #: Regexp
    # What reads the frame it stands in, so it would see another one in a def.
    FRAMES = %i[binding eval instance_eval local_variables block_given? iterator? __method__ __callee__ __dir__ caller caller_locations].freeze #: Array[Symbol]
    # The nodes that mean another thing in a def than in a block, or in a
    # class body than in a macro. A constant is looked up from the place
    # its code is written in.
    MOVED = [
      Prism::ConstantReadNode, Prism::ConstantWriteNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::YieldNode, Prism::NextNode, Prism::BreakNode, Prism::RedoNode,
      Prism::RetryNode, Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::ClassVariableReadNode, Prism::ClassVariableWriteNode,
      Prism::ItLocalVariableReadNode, Prism::SourceLineNode, Prism::SourceFileNode, Prism::AliasMethodNode, Prism::UndefNode
    ].freeze #: Array[Class]
    # What a definer gives the macro: a symbol. The macro's own result
    # keeps its type.
    MADE = %("_".to_sym) #: String

    # A statement of a macro that makes methods. lines are its own ones,
    # with those of a heredoc's text.
    Definer = Data.define(
      :node, #: Prism::CallNode
      :lines #: Range[Integer]
    )

    # A macro: its name with the last one around it, its def, the statements
    # that make methods, and the names that it makes private after them.
    Macro = Data.define(
      :asked, #: String
      :path, #: String
      :def, #: Prism::DefNode
      :definers, #: Array[Definer]
      :hidden #: Set[String]
    )

    # A change of a text: the bytes from start to stop become text.
    Edit = Data.define(
      :start, #: Integer
      :stop, #: Integer
      :text #: String
    )

    # A text that may hold a macro.
    MAKES = /\b(?:class_eval|module_eval|define_method)\b/ #: Regexp

    # What a text may run a method with whose name it does not spell.
    COMPUTES = /\b(?:send|__send__|public_send|try!?|method|public_method|instance_method|eval|\w+_eval|\w+_exec|inject|reduce|to_proc)\b|[(,]\s*&[a-z@]/ #: Regexp

    # The macros of the texts, each as `Box.load`: the ones whose callers in
    # the libraries `of` has to know.
    # @rbs texts: Array[String]
    #: (Array[String]) -> Array[String]
    def self.asked(texts)
      texts.grep(MAKES).flat_map do |text|
        result = Trees.parse(text)
        result.success? ? macros_in(result.value, "").map(&:asked) : []
      end.uniq
    end

    # The texts that change, by path. texts are all of the app's Ruby, with
    # each template as the Ruby it compiles to, or as it is where nothing
    # says that.
    # placed gives where Ruby says an instance method of a class is written,
    # and callers what the libraries pass to each of the macros `asked`.
    # @rbs texts: Hash[String, String]
    # @rbs callers: Hash[String, Array[LibraryCalls::passed]]
    # @rbs placed: ^(String, String) -> Facts::Place?
    #: (Hash[String, String], Hash[String, Array[LibraryCalls::passed]], ^(String, String) -> Facts::Place?) -> Hash[String, String]
    def self.of(texts, callers, placed)
      return {} if texts.each_value.none?(MAKES)

      texts = texts.reject { |path, _| path.start_with?("test/", "spec/") }
      trees = texts.filter_map { |path, text| (result = Trees.parse(text)).success? ? [path, result.value] : nil } #: Array[[String, Prism::Node]]
      # A template that is not read as Ruby may call a macro by its name, or
      # by one that it computes.
      unread = texts.except(*trees.map(&:first)).values.map(&:scrub)
      return {} if unread.any?(COMPUTES)

      macros = trees.flat_map { |path, tree| macros_in(tree, path) }
      macros = macros.select { |macro| unread.none?(/\b#{Regexp.escape(macro.def.name.to_s)}/) && (told_by_name?(macro) || callers[macro.asked]&.none? { fits?(macro.def, _1) }) }
      return {} if macros.empty?

      known = Redefined.macro_calls(trees)
      edits = Hash.new { |all, path| all[path] = [] } #: Hash[String, Array[Edit]]
      macros.each do |macro|
        given = known[macro.def.name] or next
        calls = trees.flat_map { |path, tree| calls_in(tree, macro.def.name).map { |owner, call| [path, owner, call] } } #: Array[[String, String, Prism::CallNode]]
        # Each call stands as a statement of a class body, on a line that
        # the defs can end.
        next unless !calls.empty? && calls.size == given.size

        added = calls.filter_map do |path, owner, call|
          code = written(macro, owner, call, placed) if ends_line?(texts.fetch(path), call)
          at = call.location.end_offset
          [path, Edit.new(start: at, stop: at, text: "; #{code}")] if code
        end #: Array[[String, Edit]]
        next unless added.size == calls.size

        added.each { |path, edit| edits[path] << edit }
        macro.definers.each { edits[macro.path].concat(blanked(_1, texts.fetch(macro.path))) }
      end
      edits.to_h { |path, found| [path, changed(texts.fetch(path), found)] }
    end

    # Whether a call that passes these values runs the method: Ruby raises
    # on one that passes more or fewer than it takes, or lacks a keyword that
    # the method requires. The keywords of a call count as one value. nil
    # may be any number.
    # @rbs node: Prism::DefNode
    # @rbs passed: LibraryCalls::passed
    #: (Prism::DefNode, LibraryCalls::passed) -> bool
    def self.fits?(node, passed)
      keywords = node.parameters&.keywords || []
      least, most = Redefined.arity(node)
      least += 1 if keywords.any?(Prism::RequiredKeywordParameterNode)
      most += 1 if most && !keywords.empty?
      passed.nil? || (passed.size >= least && (most.nil? || passed.size <= most))
    end

    # Whether the macro makes a method of one name with one text alone: the
    # name of each def holds every parameter that the def reads.
    # @rbs macro: Macro
    #: (Macro) -> bool
    def self.told_by_name?(macro)
      macro.definers.all? do |definer|
        string = definer.node.arguments&.arguments&.first
        next string.is_a?(Prism::StringNode) if definer.node.name == :define_method || !string.is_a?(Prism::InterpolatedStringNode)

        source, slots = Redefined.interpolated_template(string)
        locals = slots.map { Redefined.slot_local(_1) }
        read = ->(text) { text.scan(/__sigfactory_i(\d+)__/).flatten.map { locals[_1.to_s.to_i] }.uniq } #: ^(String) -> Array[Symbol?]
        defs = each_node(Trees.parse(source).value).grep(Prism::DefNode)
        !defs.empty? && defs.all? { |made| made.is_a?(Prism::DefNode) && (read.(made.slice) - read.(made.name.to_s)).empty? }
      end
    end

    # @rbs text: String
    # @rbs edits: Array[Edit]
    #: (String, Array[Edit]) -> String
    def self.changed(text, edits)
      bytes = text.b
      edits.sort_by { -_1.start }.each { bytes[_1.start...(_1.stop)] = _1.text.b }
      bytes.force_encoding(text.encoding)
    end

    # The macros of a file: each def with a statement of its own body that
    # makes methods. Such a call anywhere deeper runs under a condition or
    # in a loop, and one the forms here do not cover stays too, so the def
    # is no macro of these.
    # @rbs tree: Prism::Node
    # @rbs path: String
    #: (Prism::Node, String) -> Array[Macro]
    def self.macros_in(tree, path)
      defs_in(tree).filter_map do |owner, node|
        body = node.body
        next unless body.is_a?(Prism::StatementsNode) && node.name.match?(CALLABLE)
        # Code that runs first, or that holds a binding, can give a
        # parameter another value.
        next if Redefined.binds?(node) || Redefined.runs_first?(node, apart: true)

        definers = body.body.filter_map { |statement| definer(statement) }
        makes = each_node(body).count { _1.is_a?(Prism::CallNode) && (_1.name == :define_method || EVALS.include?(_1.name)) }
        next if definers.empty? || definers.size != makes

        hidden = body.body.flat_map { |statement| hidden_by(statement) }.to_set
        Macro.new(asked: "#{owner}.#{node.name}", path:, def: node, definers:, hidden:)
      end
    end

    # Each def of a tree, with the name of the class or module around it.
    # @rbs node: Prism::Node
    # @rbs owner: String
    #: (Prism::Node, ?String) -> Array[[String, Prism::DefNode]]
    def self.defs_in(node, owner = "")
      owner = node.name.to_s if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
      own = node.is_a?(Prism::DefNode) ? [[owner, node]] : [] #: Array[[String, Prism::DefNode]]
      own + node.compact_child_nodes.flat_map { defs_in(_1, owner) }
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Definer?
    def self.definer(node)
      return unless node.is_a?(Prism::CallNode) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))

      first, *rest = node.arguments&.arguments || []
      if node.name == :define_method
        block = node.block
        return unless rest.empty? && block.is_a?(Prism::BlockNode) && (first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::InterpolatedSymbolNode) || first.is_a?(Prism::InterpolatedStringNode))

        return Definer.new(node:, lines: node.location.start_line..node.location.end_line)
      end
      return unless EVALS.include?(node.name) && node.block.nil? && (first.is_a?(Prism::StringNode) || first.is_a?(Prism::InterpolatedStringNode))
      # `__FILE__, __LINE__ + 1`, which make Ruby say the file's own lines.
      return unless rest.size == 2 && rest[0].is_a?(Prism::SourceFileNode) && rest[1]&.slice&.match?(/\A__LINE__(?:\s*\+\s*1)?\z/)

      Definer.new(node:, lines: node.location.start_line..[node.location.end_line, first.closing_loc&.end_line || 0].max)
    end

    # The names that `private :one, :two` in a macro hides.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.hidden_by(node)
      return [] unless node.is_a?(Prism::CallNode) && node.receiver.nil? && node.name == :private

      (node.arguments&.arguments || []).filter_map { |name| name.unescaped if name.is_a?(Prism::SymbolNode) }
    end

    # The calls of a name that stand as a statement in the body of a class,
    # each with the class.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    # @rbs nesting: Array[String]
    #: (Prism::Node, Symbol, ?Array[String]) -> Array[[String, Prism::CallNode]]
    def self.calls_in(node, name, nesting = [])
      case node
      when Prism::ClassNode, Prism::ModuleNode
        inner = nesting + [node.constant_path.slice.delete_prefix("::")]
        body = node.body.is_a?(Prism::StatementsNode) ? node.body.body : [] #: Array[Prism::Node]
        found = [] #: Array[[String, Prism::CallNode]]
        body.each do |statement|
          found << [inner.join("::"), statement] if node.is_a?(Prism::ClassNode) && statement.is_a?(Prism::CallNode) && statement.name == name && statement.receiver.nil?
          found.concat(calls_in(statement, name, inner))
        end
        found
      when Prism::ProgramNode then calls_in(node.statements, name, nesting)
      when Prism::StatementsNode then node.body.flat_map { calls_in(_1, name, nesting) }
      else []
      end
    end

    # Whether nothing but a comment follows the call on its line.
    # @rbs text: String
    # @rbs call: Prism::CallNode
    #: (String, Prism::CallNode) -> bool
    def self.ends_line?(text, call)
      text.byteslice(call.location.end_offset..).to_s.b.match?(/\A[ \t]*(?:#[^\n]*)?\r?(?:\n|\z)/n)
    end

    # The defs that the macro makes for the call, on one line, or nil where
    # the text does not say them exactly.
    # @rbs macro: Macro
    # @rbs owner: String
    # @rbs call: Prism::CallNode
    # @rbs placed: ^(String, String) -> Facts::Place?
    #: (Macro, String, Prism::CallNode, ^(String, String) -> Facts::Place?) -> String?
    def self.written(macro, owner, call, placed)
      values = values_of(macro.def, call.arguments&.arguments || []) or return
      codes = macro.definers.map do |definer|
        names, code = definer.node.name == :define_method ? from_block(definer.node, values) : from_string(definer.node, values)
        return unless names && code

        # Ruby keeps the last definition of a name, and says whose it is.
        return unless names.all? { |name| (at = placed.call(owner, name)) && at.path == macro.path && definer.lines.cover?(at.line) }

        [names, code]
      end
      names = codes.flat_map(&:first)
      return unless names.uniq.size == names.size

      codes.map(&:last).join("; ") + names.select { macro.hidden.include?(_1) }.map { "; private :#{_1}" }.join
    end

    # The symbol that a call gives for each parameter of the macro, or nil
    # where its arguments do not say which goes where. A parameter that
    # gets anything else, or that the macro writes, has none.
    # @rbs node: Prism::DefNode
    # @rbs arguments: Array[Prism::Node]
    #: (Prism::DefNode, Array[Prism::Node]) -> Hash[Symbol, String]?
    def self.values_of(node, arguments)
      parameters = node.parameters or return ({} if arguments.empty?)
      return if parameters.rest || !parameters.posts.empty? || parameters.keyword_rest || parameters.block

      last = arguments.last
      keywords = last.is_a?(Prism::KeywordHashNode) ? last.elements : [] #: Array[Prism::Node]
      given = keywords.empty? ? arguments : arguments[0...-1] || []
      places = parameters.requireds + parameters.optionals
      return if given.size > places.size || !parameters.requireds.all?(Prism::RequiredParameterNode)

      found = {} #: Hash[Symbol, Prism::Node]
      places.zip(given) { |place, value| found[place.name] = value if value && (place.is_a?(Prism::RequiredParameterNode) || place.is_a?(Prism::OptionalParameterNode)) }
      keywords.each do |pair|
        return unless pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode)

        found[key.unescaped.to_sym] = pair.value
      end
      found.filter_map { |name, value| [name, value.unescaped] if value.is_a?(Prism::SymbolNode) && !Redefined.writes?(node, name) }.to_h
    end

    # The names and the text of the defs in a string of code.
    # @rbs node: Prism::CallNode
    # @rbs values: Hash[Symbol, String]
    #: (Prism::CallNode, Hash[Symbol, String]) -> [Array[String], String]?
    def self.from_string(node, values)
      code = spelled(node.arguments&.arguments&.first, values) or return
      result = Trees.parse(code)
      return unless result.success?

      defs = result.value.statements.body
      return unless !defs.empty? && defs.all? { |made| made.is_a?(Prism::DefNode) && made.receiver.nil? && made.name.match?(DEFINABLE) }
      nodes = each_node(result.value)
      return if nodes.any? { _1.is_a?(Prism::SourceLineNode) || _1.is_a?(Prism::SourceFileNode) }
      # Ruby looks for a constant in the module around the macro ahead of
      # the ancestors of the class, and never in what stands around the call.
      return if nodes.any? { |inner| inner.is_a?(Prism::ConstantReadNode) || (inner.is_a?(Prism::ConstantPathNode) && !inner.slice.start_with?("::")) }

      line = one_line(code) or return
      [defs.filter_map { |made| made.name.to_s if made.is_a?(Prism::DefNode) }, line]
    end

    # The name and the text of the def that `define_method(name) { ... }`
    # makes. The block reads the macro's locals, so each must have a symbol
    # here, and a send of one is written as the call it is.
    # @rbs node: Prism::CallNode
    # @rbs values: Hash[Symbol, String]
    #: (Prism::CallNode, Hash[Symbol, String]) -> [Array[String], String]?
    def self.from_block(node, values)
      block = node.block
      name = spelled(node.arguments&.arguments&.first, values)
      return unless name&.match?(DEFINABLE) && block.is_a?(Prism::BlockNode)
      # A def has no local of its own among its parameters (`|x; y|`).
      return unless block.parameters.nil? || (block.parameters.is_a?(Prism::BlockParametersNode) && block.parameters.locals.empty?)

      edits = [] #: Array[Edit]
      return unless moved(block, -1, values, edits)

      source = block.location.slice
      base = block.location.start_offset
      parameters = block.parameters.is_a?(Prism::BlockParametersNode) ? block.parameters.parameters&.location : nil
      head = parameters ? "(#{parameters.slice})" : ""
      return if parameters && edits.any? { _1.start < parameters.end_offset }

      body = block.body
      return [[name], "def #{name}#{head}; end"] unless body

      from = body.location.start_offset - base
      text = changed(source, edits.map { Edit.new(start: _1.start - base, stop: _1.stop - base, text: _1.text) }.push(Edit.new(start: 0, stop: from, text: "")))
      text = text.byteslice(0, text.bytesize - block.closing_loc.length).to_s
      line = one_line("def #{name}#{head}\n#{text}\nend") or return
      [[name], line]
    end

    # Whether the code of a block does the same in a def, with an edit for
    # each read of a local of the macro. level counts the blocks around the
    # node, from the one that becomes the def.
    # @rbs node: Prism::Node
    # @rbs level: Integer
    # @rbs values: Hash[Symbol, String]
    # @rbs edits: Array[Edit]
    #: (Prism::Node, Integer, Hash[Symbol, String], Array[Edit]) -> bool
    def self.moved(node, level, values, edits)
      return false if MOVED.any? { node.is_a?(_1) } || (node.is_a?(Prism::ConstantPathNode) && !node.slice.start_with?("::"))
      return true if node.is_a?(Prism::ConstantPathNode)

      inner = node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode) ? level + 1 : level
      if node.is_a?(Prism::LocalVariableReadNode) && node.depth > level
        value = values[node.name] or return false
        edits << Edit.new(start: node.location.start_offset, stop: node.location.end_offset, text: value.to_sym.inspect)
        return true
      end
      # A write of a local of the macro, by any of the forms that hold one.
      return false if node.respond_to?(:depth) && node.is_a?(Prism::Node) && node.public_send(:depth) > level

      if node.is_a?(Prism::CallNode)
        return false if FRAMES.include?(node.name)

        sent = sent_name(node, level, values)
        if sent
          operator = node.message_loc or return false
          first, *rest = node.arguments&.arguments || []
          return false unless first && rest.empty? && node.block.nil?

          edits << Edit.new(start: operator.start_offset, stop: node.location.end_offset, text: node.receiver ? sent : "self.#{sent}")
          receiver = node.receiver
          return receiver.nil? || moved(receiver, level, values, edits)
        end
      end
      node.compact_child_nodes.all? { moved(_1, inner, values, edits) }
    end

    # The method that `x.send(name)` calls, for a local of the macro.
    # @rbs node: Prism::CallNode
    # @rbs level: Integer
    # @rbs values: Hash[Symbol, String]
    #: (Prism::CallNode, Integer, Hash[Symbol, String]) -> String?
    def self.sent_name(node, level, values)
      first = node.arguments&.arguments&.first
      return unless SENDS.include?(node.name) && first.is_a?(Prism::LocalVariableReadNode) && first.depth > level

      values[first.name]&.then { _1 if _1.match?(CALLABLE) }
    end

    # The text of a string or a symbol with each interpolated parameter as
    # the symbol it holds, or nil where it holds anything else.
    # @rbs node: Prism::Node?
    # @rbs values: Hash[Symbol, String]
    #: (Prism::Node?, Hash[Symbol, String]) -> String?
    def self.spelled(node, values)
      case node
      when Prism::StringNode, Prism::SymbolNode then node.unescaped
      when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode
        node.parts.map do |part|
          next part.unescaped if part.is_a?(Prism::StringNode)

          name = Redefined.slot_local(part) or return
          values[name] or return
        end.join
      end
    end

    # The code on one line, without its comments, or nil where a string
    # holds a line of its own.
    # @rbs code: String
    #: (String) -> String?
    def self.one_line(code)
      result = Prism.parse_lex(code)
      return unless result.success?

      edits = [] #: Array[Edit]
      result.value.last.each do |token, _|
        text = case token.type
               when :NEWLINE then "; "
               when :IGNORED_NEWLINE, :COMMENT then " "
               when :HEREDOC_START, :EMBDOC_BEGIN, :__END__ then return
               else next
               end
        edits << Edit.new(start: token.location.start_offset, stop: token.location.end_offset, text:)
      end
      line = changed(code, edits).gsub(/[ \t]+/, " ").gsub(/(?: ?; ?)+/, "; ").strip.delete_suffix(";")
      line unless line.include?("\n") || shape(line) != shape(code)
    end

    # The kinds of the nodes of a text, which a move of its lines keeps.
    # @rbs code: String
    #: (String) -> Array[String]
    def self.shape(code) = each_node(Trees.parse(code).value).map { |node| "#{node.class}#{node.respond_to?(:unescaped) ? node.public_send(:unescaped) : ""}" }

    # The edits that leave a definer's lines empty and its value a symbol.
    # @rbs definer: Definer
    # @rbs text: String
    #: (Definer, String) -> Array[Edit]
    def self.blanked(definer, text)
      node = definer.node
      own = Edit.new(start: node.location.start_offset, stop: node.location.end_offset, text: MADE + ("\n" * node.location.slice.count("\n")))
      string = node.arguments&.arguments&.first
      return [own] unless (string.is_a?(Prism::StringNode) || string.is_a?(Prism::InterpolatedStringNode)) && string.opening&.start_with?("<<")

      closing = string.closing_loc or return [own]
      first = text.b.index("\n", node.location.end_offset).to_i + 1
      [own, Edit.new(start: first, stop: closing.end_offset, text: "\n" * text.byteslice(first...closing.end_offset).to_s.count("\n"))]
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.each_node(node)
      nodes = [node] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes
    end
  end
end
