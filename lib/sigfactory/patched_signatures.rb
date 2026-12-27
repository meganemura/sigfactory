# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "rbs"
require_relative "trees"
require_relative "value_origins"
require_relative "patch_forms"

module Sigfactory
  # The signatures of the methods a change touches, as they were and as they
  # are, for whoever reads the patch. It is pure: the app's Ruby texts and
  # signature files of both sides and the decisions of the last run in, one
  # row per method out, and the rows as text. It knows Prism and RBS, and
  # nothing of git, files, or the checker. It gives no type: it prints what
  # the signature files say, and ValueOrigins says where a value with no type
  # comes from.
  #
  # A method counts as touched where its code differs, comments and layout
  # left out, so one that only moved to another line or file is not. It does
  # not read the lines of the diff: a line taken out of a method changes the
  # method, and no line of the patch stands in it any more.
  module PatchedSignatures
    # A def of the app: its owner and name as the signature files write them,
    # `self.` in front of the name of one of the class.
    Def = Data.define(
      :owner, #: String
      :name, #: String
      :path, #: String
      :line, #: Integer
      :node #: Prism::DefNode
    )

    # A method with its signature on each side, nil where it has none there.
    # touched is false where the change alters the signature and not the code.
    Row = Data.define(
      :owner, #: String
      :name, #: String
      :path, #: String
      :line, #: Integer
      :before, #: String?
      :after, #: String?
      :touched, #: bool
      :rewrite, #: String?
      :new_result, #: bool
      :notes #: Array[String]
    )

    # @rbs!
    #   type signature = RBS::AST::Members::MethodDefinition
    #   type signatures = Hash[[String, String], signature]

    # @rbs before: Hash[String, String]
    # @rbs after: Hash[String, String]
    # @rbs signed_before: Array[String]
    # @rbs signed_after: Array[String]
    # @rbs decisions: Results::Decisions
    #: (before: Hash[String, String], after: Hash[String, String], signed_before: Array[String], signed_after: Array[String], decisions: Results::Decisions, ?added: Hash[String, Set[Integer]]) -> Array[Row]
    def self.rows(before:, after:, signed_before:, signed_after:, decisions:, added: {})
      old = defs(before)
      new = defs(after)
      # An unchanged file needs only one parse. Merge in each side's
      # order, since a later declaration can replace an earlier one.
      parsed = {} #: Hash[String, signatures]
      was = signed(signed_before, parsed)
      now = signed(signed_after, parsed)
      ordinary = ordinary_receivers(after)
      origins = ValueOrigins.new(after, decisions)
      (new.keys | old.keys).filter_map do |key|
        # A method that the change takes out stands where it stood.
        at = new[key] || old.fetch(key)
        touched = !same?(old[key], new[key])
        sides = [old[key] && was[key], new[key] && now[key]].map { _1 && written(_1) }
        # A method that no signature holds is one that sigfactory could not
        # place, as a def in a block, and there is nothing to say of it.
        next if sides.none? || (!touched && sides[0] == sides[1])

        member = new[key] && now[key]
        notes = [] #: Array[String]
        notes = notes(at, member, origins) if member
        previous = was[key]
        unknown = member && member.overloads.any? { _1.method_type.type.return_type.to_s.match?(/\buntyped\b/) }
        fresh = !previous || previous.overloads.none? { _1.method_type.type.return_type.to_s.match?(/\buntyped\b/) }
        rewrite = PatchForms.rewrite(at, added.fetch(at.path, Set.new), now, ordinary:) if unknown && fresh && touched
        Row.new(rewrite:, new_result: !!unknown && fresh, owner: at.owner, name: at.name, path: at.path, line: at.line, before: sides[0], after: sides[1], touched:, notes:)
      end
    end

    # The rows as a diff of RBS, which a pull request shows in color. The
    # methods whose code did not change stand apart and last, since the patch
    # does not show them at all.
    # @rbs rows: Array[Row]
    #: (Array[Row]) -> String
    def self.text(rows)
      touched, reached = rows.partition(&:touched)
      parts = [] #: Array[String]
      parts << fenced(touched) unless touched.empty?
      parts << "Changed with them, though their code did not:\n\n#{fenced(reached)}" unless reached.empty?
      parts.join("\n")
    end

    # @rbs rows: Array[Row]
    #: (Array[Row]) -> String
    def self.fenced(rows)
      lines = ["```diff"]
      rows.group_by { [_1.path, _1.owner] }.sort_by(&:first).each do |(path, owner), group|
        lines << "# #{path}" << " class #{short(owner.to_s)}"
        group.sort_by(&:line).each do |row|
          if row.before == row.after
            lines << "   #{row.after}"
          else
            lines << "-  #{row.before}" if row.before
            lines << "+  #{row.after}" if row.after
          end
          row.notes.each { lines << "     # #{_1}" }
        end
        lines << " end"
      end
      "#{lines.join("\n")}\n```\n"
    end
    private_class_method :fenced

    # Only suggest direct calls on a class whose inheritance we can
    # account for. BasicObject has no public_send, so even the dispatch
    # itself can end up in method_missing.
    #: (Hash[String, String]) -> Set[String]
    def self.ordinary_receivers(texts)
      ordinary = Set.new #: Set[String]
      return ordinary unless texts.values.any? { _1.include?("public_send") }

      seen = Set.new #: Set[String]
      texts.each_value do |text|
        tree = Trees.of(text).value
        return ordinary.clear if overrides_dispatch?(tree)

        tree.statements.body.each do |node|
          next unless node.is_a?(Prism::ClassNode)

          owner = "::#{node.constant_path.slice.delete_prefix("::")}"
          parent = node.superclass
          if seen.include?(owner) || (parent && !%w[Object ::Object].include?(parent.slice))
            ordinary.delete(owner)
          else
            ordinary.add(owner)
          end
          seen.add(owner)
        end
      end
      ordinary
    end

    # Aliases and generated methods need not appear in the signatures.
    # A computed name could also replace public_send.
    #: (Prism::Node) -> bool
    def self.overrides_dispatch?(node)
      case node
      when Prism::DefNode
        return true if %i[public_send method_missing].include?(node.name)
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        # A conditional class definition or Class.new(BasicObject)
        # can supply the superclass before a class is reopened.
        return true if node.name == :BasicObject
      when Prism::StringNode, Prism::SymbolNode
        # A method name used as data can reach alias_method or
        # define_method through send, a bound method or a helper.
        return true if node.unescaped.match?(/\b(?:public_send|method_missing|BasicObject|alias_method|define_method|define_singleton_method|undef_method|remove_method)\b/)
      when Prism::AliasMethodNode
        return true unless other_name?(node.new_name)
      when Prism::CallNode
        if %i[alias_method define_method define_singleton_method remove_method undef_method].include?(node.name)
          return true unless other_name?(node.arguments&.arguments&.first)
        end
      when Prism::UndefNode
        return true unless node.names.all? { other_name?(_1) }
      end
      node.compact_child_nodes.any? { overrides_dispatch?(_1) }
    end

    #: (Prism::Node?) -> bool
    def self.other_name?(node)
      (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && node.unescaped != "public_send"
    end

    # Every def that stands in a class or module by name, with the last one of
    # a name, which is the one Ruby runs.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String], ?possible: Set[String]?) -> Hash[[String, String], Def]
    def self.defs(texts, possible: nil)
      found = {} #: Hash[[String, String], Def]
      texts.each { |path, text| walk(Trees.of(text).value, "", false, possible:) { |owner, name, node| found[[owner, name]] = Def.new(owner:, name:, path:, line: node.location.start_line, node:) } }
      found
    end

    # @rbs node: Prism::Node
    # @rbs owner: String
    # @rbs singleton: bool
    #: (Prism::Node, String, bool, ?possible: Set[String]?) { (String, String, Prism::DefNode) -> void } -> void
    def self.walk(node, owner, singleton, possible: nil, &found)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        path = node.constant_path
        return unless path.is_a?(Prism::ConstantReadNode) || path.is_a?(Prism::ConstantPathNode)

        begin
          named = path.full_name
        rescue Prism::ConstantPathNode::DynamicPartsInConstantPathError, Prism::ConstantPathNode::MissingNodesInConstantPathError
          return
        end
        inner = named.start_with?("::") ? named : "#{owner}::#{named}"
        node.body&.then { walk(_1, inner, false, possible:, &found) }
      when Prism::SingletonClassNode
        node.body&.then { walk(_1, owner, true, possible:, &found) } if node.expression.is_a?(Prism::SelfNode)
      when Prism::DefNode
        return if owner.empty? || !(node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))

        possible << "#{owner.delete_prefix("::")}#{singleton || node.receiver ? "." : "#"}#{node.name}" if possible
        found.call(owner, "#{"self." if singleton || node.receiver}#{node.name}", node)
      when Prism::CallNode
        # A concern's class_methods block is its module ClassMethods. What
        # any other block does with a def is not known here.
        body = node.block
        if node.name == :class_methods && node.receiver.nil? && body.is_a?(Prism::BlockNode)
          body.body&.then { walk(_1, "#{owner}::ClassMethods", false, possible:, &found) }
        else
          # `private def total`
          node.arguments&.arguments&.each { walk(_1, owner, singleton, possible:, &found) if _1.is_a?(Prism::DefNode) }
        end
      when Prism::IfNode, Prism::UnlessNode, Prism::ElseNode, Prism::CaseNode, Prism::WhenNode,
           Prism::CaseMatchNode, Prism::InNode, Prism::RescueNode, Prism::EnsureNode
        # A conditional definition can rule out a rename. It cannot tell
        # us which body to show in the signature diff.
        return unless possible

        node.compact_child_nodes.each { |child| walk(child, owner, singleton, possible:) { |_, _, _| } }
      when Prism::ProgramNode, Prism::StatementsNode, Prism::BeginNode
        node.compact_child_nodes.each { walk(_1, owner, singleton, possible:, &found) }
      end
    end

    # The range of an endless def can stop at a heredoc opener.
    # Keep the body through the last terminator, including interpolation.
    #: (Prism::DefNode) -> String
    def self.source(node)
      text = node.slice
      return text unless text.include?("<<")

      span = node.location
      Trees.nodes(node).each do |part|
        case part
        when Prism::StringNode, Prism::InterpolatedStringNode, Prism::XStringNode, Prism::InterpolatedXStringNode
          closing = part.closing_loc
          span = span.join(closing) if closing && closing.end_offset > span.end_offset
        end
      end
      span.slice
    end

    # @rbs one: Def?
    # @rbs other: Def?
    #: (Def?, Def?) -> bool
    def self.same?(one, other)
      return false unless one && other

      # Most defs of an app stand as they were, and lexing them all takes
      # longer than the rest of the work.
      left = source(one.node)
      right = source(other.node)
      left == right || code(left) == code(right)
    end
    private_class_method :same?

    # The code of a def as its tokens say it, with no comment and no layout.
    #: (String) -> String
    def self.code(text)
      Prism.lex(text).value.map { _1[0] }.reject { %i[COMMENT NEWLINE IGNORED_NEWLINE EOF].include?(_1.type) }.map(&:value).join(" ")
    end
    private_class_method :code

    # The methods the signature files write.
    # @rbs texts: Array[String]
    #: (Array[String], Hash[String, signatures]) -> signatures
    def self.signed(texts, parsed)
      methods = {} #: signatures
      texts.each do |text|
        parsed[text] ||= begin
          file = {} #: signatures
          RBS::Parser.parse_signature(text).last.each { read(_1, "", file) }
          file
        end
        methods.merge!(parsed.fetch(text))
      end
      methods
    end
    private_class_method :signed

    # @rbs declaration: untyped
    # @rbs outer: String
    # @rbs methods: signatures
    #: (untyped, String, signatures) -> void
    def self.read(declaration, outer, methods)
      return unless declaration.is_a?(RBS::AST::Declarations::Class) || declaration.is_a?(RBS::AST::Declarations::Module)

      named = declaration.name.to_s
      owner = named.start_with?("::") ? named : "#{outer}::#{named}"
      declaration.members.each do |member|
        if member.is_a?(RBS::AST::Members::MethodDefinition)
          methods[[owner, "#{"self." if member.kind == :singleton}#{member.name}"]] = member
        else
          read(member, owner, methods)
        end
      end
    end
    private_class_method :read

    # A signature as a person would write it: with no `::` in front, with no
    # block where the file only says that Ruby lets one be passed, and without
    # the overload that no caller fits, which is there for the checker alone.
    # @rbs member: signature
    #: (signature) -> String
    def self.written(member)
      overloads = member.overloads.reject { _1.method_type.to_s.include?("::for_the_body_alone") }.map do |overload|
        type = overload.method_type
        block = type.block
        type = type.update(block: nil) if block && !block.required && block.type.is_a?(RBS::Types::UntypedFunction)
        type.to_s
      end
      "#{"private " if member.visibility == :private}def #{"self." if member.kind == :singleton}#{member.name}: #{short(overloads.join(" | "))}"
    end
    private_class_method :written

    # @rbs type: String
    #: (String) -> String
    def self.short(type) = type.gsub(/(?<![\w:])::(?=[A-Z_])/, "").gsub(/\bSigfactory::(?=_Needs_)/, "")
    private_class_method :short

    # Where a value comes from whose class the signature does not name. An
    # interface says in its name what the body asks of the value.
    # @rbs at: Def
    # @rbs member: signature
    # @rbs origins: ValueOrigins
    #: (Def, signature, ValueOrigins) -> Array[String]
    def self.notes(at, member, origins)
      open = /\buntyped\b|::_Needs_/
      types = member.overloads.map { _1.method_type.type }
      notes = types.flat_map { parameters(_1) }.select { _2.match?(open) }.map(&:first).uniq.filter_map do |name|
        origins.parameter(at.owner, at.name, name)&.then { "#{name}: #{_1}" }
      end
      result = origins.result(at.owner, at.name) if types.any? { _1.return_type.to_s.match?(open) }
      result ? [*notes, "returns #{result}"] : notes
    end
    private_class_method :notes

    # @rbs function: untyped
    #: (untyped) -> Array[[String, String]]
    def self.parameters(function)
      return [] unless function.is_a?(RBS::Types::Function)

      rests = [function.rest_positionals, function.rest_keywords].compact
      named = [*function.required_positionals, *function.optional_positionals, *function.trailing_positionals, *rests].select(&:name).map { [_1.name.to_s, _1.type.to_s] } #: Array[[String, String]]
      keywords = function.required_keywords.merge(function.optional_keywords).map { |name, param| [name.to_s, param.type.to_s] } #: Array[[String, String]]
      named + keywords
    end
    private_class_method :parameters
  end
end
