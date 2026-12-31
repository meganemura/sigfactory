# frozen_string_literal: true
# rbs_inline: enabled

# Total translator from Prism AST nodes to the Core Ruby representation
# modeled in verification/lean/CoreRuby.lean and CoreRubyPrecision.lean.
#
# Responsibility: map every Prism::Node subclass either to a Core Ruby term
# or conservatively to Havoc, and report all unhandled node classes and all
# havoc sites encountered during translation.
#
# Boundary: does not run Steep, does not load or execute target Ruby code,
# and does not modify lib/.

require_relative "../trees"
require "set"

module Sigfactory
  module Semantics
    Lit = Data.define(:ty)
    IvarRead = Data.define(:name)
    IvarWrite = Data.define(:name, :rhs)
    Seq = Data.define(:exprs)
    Branch = Data.define(:cond, :then_branch, :else_branch)
    Loop = Data.define(:cond, :body)
    Call = Data.define(:recv, :name, :args, :blk)
    Ext = Data.define(:hyps, :recv, :args, :blk)
    Given = Data.define(:site, :ty, :inner)
    HavocAt = Data.define(:host, :reason, :node_class, :line)
    Havoc = Data.define(:reason, :node_class, :line)
    MethodDef = Data.define(:name, :body)
    Mixin = Data.define(:host, :kind, :target)
    ConstAlias = Data.define(:name, :target)
    AliasDef = Data.define(:owner, :new_name, :old_name)
    ClassDef = Data.define(:name, :superclass, :methods, :singleton_methods, :body_exprs)
    ModuleDef = Data.define(:name, :methods, :singleton_methods, :body_exprs)
    Program = Data.define(:classes, :modules, :mixins, :const_aliases, :aliases, :top_level, :havocs)

    class Translator
      # @rbs @hypotheses: Set[String]
      # @rbs @rails_generated: Set[String]
      # @rbs @site_types: Hash[String, String | [String, String]]
      # @rbs @classes: Array[ClassDef]
      # @rbs @modules: Array[ModuleDef]
      # @rbs @mixins: Array[Mixin]
      # @rbs @aliases: Array[AliasDef]
      # @rbs @const_aliases: Array[ConstAlias]
      # @rbs @havocs: Array[Havoc]
      # @rbs @namespace_paths: Set[String]
      # @rbs @defined_constants: Set[String]
      # @rbs @defined_methods: Set[Symbol]
      # @rbs @attr_writers: Hash[String, Set[String]]
      # @rbs @all_attr_writer_names: Set[String]
      # @rbs @foreign_attr_writes: Hash[String, Array[IvarWrite]]

      # [class or module name, method name] of each instance method whose body
      # the translation keeps value-exact (VALUE_EXACT_NODES).
      attr_reader :exact_results #: Set[[String, String]]
      # Class or module name => each literal Symbol or String passed to a call on
      # self in its body (attr_reader :x, delegate :x, has_many :x, ...): a name
      # code outside the translation may define a method by.
      attr_reader :body_names #: Hash[String, Set[String]]

      # Short allowlist of Ruby core methods that are non-havoc under the stated
      # premise: no object allocation that skips `initialize`, no reflection or
      # metaprogramming on receiver/arguments, and no arbitrary code execution.
      # Any call whose name is neither defined in the program nor in this list
      # is mapped conservatively to Havoc.
      SAFE_CORE_METHODS = %i[
        new
        + - * / % ** +@ -@ == != === <=> < <= > >= & | ^ ~ << >> ! [] []=
        nil? empty? zero? positive? negative? is_a? kind_of? instance_of?
        respond_to? equal? eql? hash class frozen? freeze
        to_s to_str to_i to_int to_f to_r to_c to_sym to_a to_ary to_h to_hash inspect
        Integer Float String Array Hash
        length size count bytesize chars bytes
        abs round floor ceil clamp succ next pred even? odd? between?
        min max minmax sum first last fetch dig key? has_key? include? member?
        keys values merge compact flatten uniq reverse sort join split
        strip lstrip rstrip chomp chop downcase upcase capitalize
        start_with? end_with? match? sub gsub tr delete slice index rindex
        push pop shift unshift append concat clear replace dup clone
        each each_with_index each_with_object map collect select filter reject
        find detect any? all? none? one? reduce inject flat_map zip take drop
        group_by sort_by min_by max_by times upto downto step
        puts print p warn raise fail
        private protected public module_function attr_reader
      ].to_set.freeze

      # A reopening can inherit methods that are absent from the input.
      # Collect names only, without resolving autoloads or evaluating app code.
      PRELOADED_ROOTS = Object.constants(false).map(&:to_s).to_set.freeze

      MIXIN_CALLS = %i[include prepend extend].to_set.freeze
      REFLECTION_CALLS = %i[
        instance_variable_set remove_instance_variable
        eval class_eval module_eval instance_eval instance_exec
      ].to_set.freeze
      SEND_CALLS = %i[send public_send __send__].to_set.freeze

      # Ruby core methods that write instance variables, define, alias, or
      # remove methods, change ancestors or constants, run code for another
      # self, or hand out a callable for any method name. The named
      # hypotheses speak of library code that leaves an app object alone;
      # these methods are how the app itself does the opposite, so a call of
      # one stays havoc under every hypothesis (each was a counterexample
      # under the first cut, which read them as library calls).
      CORE_META_CALLS = %i[
        define_method define_singleton_method singleton_class remove_method undef_method
        to_enum enum_for
        attr attr_writer attr_accessor instance_method public_instance_method
        method public_method singleton_method bind bind_call to_proc
        class_exec module_exec const_set remove_const class_variable_set remove_class_variable
        refine using import_methods append_features prepend_features extend_object
        binding instance_variable_get
        each_object _id2ref
      ].to_set.freeze
      # Deserializers allocate objects of any class and write their instance
      # variables from data, so no hypothesis makes a load leave app objects
      # alone.
      DESERIALIZERS = %w[Marshal YAML Psych JSON Oj].to_set.freeze
      DESERIALIZE_CALLS = %i[load restore unsafe_load safe_load load_file unsafe_load_file safe_load_file load_stream unsafe_load_stream].to_set.freeze

      def initialize(hypotheses: [], rails_generated: [], site_types: {})
        @hypotheses = hypotheses.map(&:to_s).to_set
        @rails_generated = rails_generated.map(&:to_s).to_set
        @site_types = site_types || {}
      end

      # Prism::Node subclasses explicitly handled by translate_node.
      # Any Prism::Node subclass not listed here is mapped to Havoc.
      # Node kinds whose translation keeps the value Ruby gives, not only the
      # writes: the method result rule reads a body's value, the ivar rule reads
      # only its writes. Anything else (return, next, break, and/or, case,
      # rescue, ensure, multiple assignment, ...) is translated for its writes
      # alone, so a method whose body holds one gets no result type (allowlist).
      VALUE_EXACT_NODES = [
        Prism::StatementsNode, Prism::IntegerNode, Prism::FloatNode, Prism::StringNode,
        Prism::InterpolatedStringNode, Prism::EmbeddedStatementsNode, Prism::SymbolNode,
        Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::ArrayNode, Prism::HashNode,
        Prism::KeywordHashNode, Prism::AssocNode, Prism::RangeNode, Prism::RegularExpressionNode,
        Prism::IfNode, Prism::UnlessNode, Prism::ElseNode, Prism::ParenthesesNode,
        Prism::WhileNode, Prism::UntilNode,
        Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode,
        Prism::LocalVariableReadNode, Prism::LocalVariableWriteNode,
        Prism::CallNode, Prism::ArgumentsNode, Prism::SelfNode,
        Prism::ConstantReadNode, Prism::ConstantPathNode
      ].to_set.freeze
      # Calls the translator answers with nil whatever Ruby returns.
      VALUE_INEXACT_CALLS = (MIXIN_CALLS | %i[alias_method attr_writer attr_accessor attr_reader]).freeze

      HANDLED_NODES = [
        Prism::ProgramNode,
        Prism::StatementsNode,
        Prism::ClassNode,
        Prism::ModuleNode,
        Prism::DefNode,
        Prism::AliasMethodNode,
        Prism::ConstantWriteNode,
        Prism::BlockNode,
        Prism::BlockParametersNode,
        Prism::ParametersNode,
        Prism::RequiredParameterNode,
        Prism::OptionalParameterNode,
        Prism::RestParameterNode,
        Prism::RequiredKeywordParameterNode,
        Prism::OptionalKeywordParameterNode,
        Prism::KeywordRestParameterNode,
        Prism::BlockParameterNode,
        Prism::ArgumentsNode,
        Prism::KeywordHashNode,
        Prism::AssocNode,
        Prism::InstanceVariableReadNode,
        Prism::InstanceVariableWriteNode,
        Prism::InstanceVariableOrWriteNode,
        Prism::InstanceVariableAndWriteNode,
        Prism::InstanceVariableOperatorWriteNode,
        Prism::LocalVariableReadNode,
        Prism::LocalVariableWriteNode,
        Prism::LocalVariableOrWriteNode,
        Prism::LocalVariableAndWriteNode,
        Prism::LocalVariableOperatorWriteNode,
        Prism::ConstantReadNode,
        Prism::ConstantPathNode,
        Prism::SelfNode,
        Prism::IntegerNode,
        Prism::FloatNode,
        Prism::StringNode,
        Prism::InterpolatedStringNode,
        Prism::EmbeddedStatementsNode,
        Prism::SymbolNode,
        Prism::TrueNode,
        Prism::FalseNode,
        Prism::NilNode,
        Prism::ArrayNode,
        Prism::HashNode,
        Prism::RangeNode,
        Prism::RegularExpressionNode,
        Prism::IfNode,
        Prism::UnlessNode,
        Prism::ElseNode,
        Prism::CaseNode,
        Prism::WhenNode,
        Prism::WhileNode,
        Prism::UntilNode,
        Prism::AndNode,
        Prism::OrNode,
        Prism::ParenthesesNode,
        Prism::BeginNode,
        Prism::RescueNode,
        Prism::EnsureNode,
        Prism::RescueModifierNode,
        Prism::ReturnNode,
        Prism::BreakNode,
        Prism::NextNode,
        Prism::CallNode,
        Prism::SuperNode,
        Prism::ForwardingSuperNode,
        Prism::YieldNode,
        Prism::MultiWriteNode,
        Prism::BlockArgumentNode,
        Prism::LambdaNode,
        Prism::ItLocalVariableReadNode,
        Prism::ItParametersNode,
        Prism::SplatNode,
        Prism::AssocSplatNode,
        Prism::ImplicitNode,
        Prism::InterpolatedRegularExpressionNode,
        Prism::InterpolatedSymbolNode,
        Prism::LocalVariableTargetNode,
        Prism::InstanceVariableTargetNode,
        Prism::CallTargetNode,
        Prism::DefinedNode,
        Prism::NumberedReferenceReadNode,
        Prism::SingletonClassNode,
        Prism::CallOrWriteNode,
        Prism::CallOperatorWriteNode,
        Prism::IndexOrWriteNode,
        Prism::IndexOperatorWriteNode
      ].to_set.freeze

      def self.all_prism_node_classes
        Prism.constants
             .map { |c| Prism.const_get(c) }
             .select { |v| v.is_a?(Class) && v < Prism::Node }
             .sort_by(&:name)
      end

      def self.unhandled_node_classes
        all_prism_node_classes.reject { |klass| HANDLED_NODES.include?(klass) }
      end

      def translate(source)
        translate_files([source])
      end

      # Parse in file scope. Keep the virtual line numbers used by site
      # hypotheses, without sharing local variables or __END__ markers.
      #: (Array[String]) -> Program
      def translate_files(sources)
        line = 1
        results = sources.map do |source|
          result = Trees.parse(source, line: line)
          line += source.count("\n") + 1
          result
        end
        @havocs = [] #: Array[Havoc]
        @classes = [] #: Array[ClassDef]
        @modules = [] #: Array[ModuleDef]
        @mixins = [] #: Array[Mixin]
        @const_aliases = [] #: Array[ConstAlias]
        @aliases = [] #: Array[AliasDef]
        @exact_results = Set.new
        @body_names = Hash.new { |h, k| h[k] = Set.new }
        @namespace_paths = Set.new
        @defined_constants = Set.new
        @defined_methods = Set.new
        @attr_writers = Hash.new { |h, k| h[k] = Set.new }
        @all_attr_writer_names = Set.new
        @foreign_attr_writes = Hash.new { |h, k| h[k] = [] }
        unless results.all?(&:success?)
          h = Havoc.new(reason: "parse_error", node_class: "Prism::ParseResult", line: 1)
          @havocs << h
          return Program.new(classes: [], modules: [], mixins: [], const_aliases: [], aliases: [], top_level: [h], havocs: @havocs)
        end

        results.each { |result| collect_defined_methods(result.value, []) }
        top = results.map { |result| translate_node(result.value, []) }
        attach_foreign_attr_writes!
        Program.new(
          classes: @classes,
          modules: @modules,
          mixins: @mixins,
          const_aliases: @const_aliases,
          aliases: @aliases,
          top_level: top,
          havocs: @havocs
        )
      end

      private

      def attach_foreign_attr_writes!
        # An alias can invoke a generated writer under any name, even
        # without a trailing '='. The first edge out of the writer also
        # covers chains of aliases and inherited calls. Keep the unknown
        # value on that field alone, including when the caller is foreign.
        @aliases.each do |entry|
          original = entry.old_name.to_s
          next unless original.end_with?("=")

          name = original.delete_suffix("=")
          next unless @all_attr_writer_names.include?(name)

          @foreign_attr_writes[name] << IvarWrite.new(name: "@#{name}", rhs: Lit.new(ty: :unknown))
        end
        return if @foreign_attr_writes.empty?

        @classes.map! do |cls|
          writers = @attr_writers[cls.name]
          extra = writers.flat_map { |w| @foreign_attr_writes[w] }
          extra.empty? ? cls : cls.with(body_exprs: cls.body_exprs + extra)
        end
        @modules.map! do |mod|
          writers = @attr_writers[mod.name]
          extra = writers.flat_map { |w| @foreign_attr_writes[w] }
          extra.empty? ? mod : mod.with(body_exprs: mod.body_exprs + extra)
        end
      end

      # A hook can return a different namespace before the nominal one
      # exists. A later declaration does not validate that earlier lookup.
      #: (Symbol, Prism::Node) -> void
      def register_method(name, node)
        record_havoc("unresolved_namespace", node) if name == :const_missing
        @defined_methods << name
      end

      def collect_defined_methods(node, nesting, enclosing_method = nil, direct = false)
        return if node.nil?

        case node
        when Prism::ClassNode, Prism::ModuleNode
          raw_path = node.constant_path.slice
          # Inside another namespace the leading constant of A::B may
          # resolve outside that namespace. A frame premise cannot settle
          # which class or module receives these method definitions.
          qualified = raw_path.include?("::") && !raw_path.start_with?("::")
          if !literal_parent?(node.constant_path) || (qualified && !nesting.empty?)
            record_havoc("unresolved_namespace", node.constant_path)
          end
          inner = raw_path.start_with?("::") ? [raw_path.delete_prefix("::")] : nesting + [raw_path]
          # Top-level constants are stored on Object. Keeping a separate
          # table for Object::Cart would hide writes from Cart.
          record_havoc("unresolved_namespace", node) if inner.first == "Object" && inner.size > 1
          # A missing superclass in the syntax is not evidence for Object
          # when the class already exists (e.g. StandardError < Exception).
          root = inner.first.to_s.partition("::").first
          if PRELOADED_ROOTS.include?(root) && !%w[BasicObject Object Module Class].include?(root)
            record_havoc("unresolved_namespace", node)
          end
          @namespace_paths << inner.join("::")
          if node.is_a?(Prism::ClassNode) && (parent = constant_name(node.superclass))
            @namespace_paths << parent
          end
          @defined_constants << inner.join("::")
          node.compact_child_nodes.each do |child|
            collect_defined_methods(child, inner, enclosing_method, child.equal?(node.body))
          end
          return
        when Prism::ConstantWriteNode
          # A later syntactic alias may not execute. Keep the targets
          # of earlier assignments visible through alias chains too.
          target = constant_name(node.value)
          @namespace_paths << target if target
          record_havoc("unresolved_namespace", node) if nesting.first == "Object"
          @defined_constants << (nesting + [node.name.to_s]).join("::")
        when Prism::DefNode
          # A nested def can install an instance method from a singleton
          # method. Its lexical receiver does not identify its write target.
          record_havoc("nested_def", node) if enclosing_method
          # A conditional or wrapped definition can replace a direct
          # declaration without appearing in the direct method table.
          if !direct && !node.receiver && !nesting.empty?
            @body_names[nesting.join("::")] << node.name.to_s
          end
          enclosing_method = node.name
          register_method(node.name, node)
        when Prism::BlockNode, Prism::LambdaNode
          # Class.new and other factories may install these methods on
          # a subclass outside the lexical hierarchy.
          # Default arguments also execute with the factory's receiver.
          if node.breadth_first_search { |child| child.is_a?(Prism::DefNode) }
            record_havoc("unresolved_namespace", node)
          end
        when Prism::BlockArgumentNode
          # Inspect the operand independently of the enclosing send.
          # Super and calls with specialised translation also accept &.
          callable = node.expression
          unless callable.is_a?(Prism::NilNode) ||
                 (callable.is_a?(Prism::SymbolNode) && !meta_name?(callable.unescaped.to_sym))
            record_havoc("indirect_block", node)
          end
        when Prism::SuperNode, Prism::ForwardingSuperNode
          # A writer override can send a different value to the inherited
          # store. The caller's RHS alone cannot account for that write.
          record_havoc("writer_super", node) if enclosing_method.to_s.end_with?("=")
        when Prism::AliasMethodNode
          record_havoc("unresolved_namespace", node) unless direct && !nesting.empty?
          old_name = literal_sym_or_str(node.old_name)
          record_havoc("indirect_alias", node) if old_name && indirect_dispatch?(old_name.to_sym)
          if (n = literal_sym_or_str(node.new_name))
            register_method(n.to_sym, node)
          end
        when Prism::CallNode
          if MIXIN_CALLS.include?(node.name)
            refs = node.arguments&.arguments.to_a.dup #: Array[Prism::Node]
            refs << node.receiver if node.receiver
            refs.each do |ref|
              name = constant_name(ref)
              @namespace_paths << name if name
            end
          end
          # Inside a helper the receiver may be an instance or another
          # class. A lexical mixin edge would miss its actual ancestors.
          if MIXIN_CALLS.include?(node.name) && !direct && !nesting.empty? &&
             (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
            record_havoc("unresolved_namespace", node)
          end
          if node.name == :alias_method && node.arguments && node.arguments.arguments.size == 2
            local_owner = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
            record_havoc("unresolved_namespace", node) unless direct && local_owner && !nesting.empty?
            old_name = literal_sym_or_str(node.arguments.arguments[1])
            record_havoc("indirect_alias", node) if old_name && indirect_dispatch?(old_name.to_sym)
            if (n = literal_sym_or_str(node.arguments.arguments[0]))
              register_method(n.to_sym, node)
            end
          elsif node.name == :attr_reader && node.arguments
            local_owner = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
            literal = node.arguments.arguments.all? { |arg| literal_sym_or_str(arg) }
            record_havoc("unresolved_namespace", node) unless direct && local_owner && literal
            node.arguments.arguments.each do |arg|
              if (n = literal_sym_or_str(arg))
                register_method(n.to_sym, node)
              end
            end
          elsif (node.name == :attr_writer || node.name == :attr_accessor) && node.arguments
            # A helper installed via extend can run with another class as
            # self. Only direct declarations have a known lexical owner.
            local_owner = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
            literal = node.arguments.arguments.all? { |arg| literal_sym_or_str(arg) }
            record_havoc("unknown_writer_owner", node) unless direct && local_owner && literal
            owner = nesting.join("::")
            node.arguments.arguments.each do |arg|
              if (n = literal_sym_or_str(arg))
                register_method(n.to_sym, node) if node.name == :attr_accessor
                # The generated setter can replace an explicit x= even
                # when the declaration only names the field x.
                @body_names[owner] << "#{n}="
                @defined_methods << :"#{n}="
                @attr_writers[owner] << n unless owner.empty?
                @all_attr_writer_names << n
              end
            end
          end
        end

        statements = direct && node.is_a?(Prism::StatementsNode)
        node.compact_child_nodes.each { |child| collect_defined_methods(child, nesting, enclosing_method, statements) }
      end

      def wrap_given(node, name, rhs)
        return rhs unless @hypotheses.include?("H_checker_site")

        key = "#{node.location.start_line}:#{name}"
        entry = @site_types.fetch(key, nil)
        return rhs if entry.nil?

        site, ty = entry.is_a?(Array) ? entry : [key, entry]
        return rhs if ty.nil? || ty.empty? || ty == "untyped" || ty == "unknown"

        Given.new(site: site.to_s, ty: ty.to_s, inner: rhs)
      end

      def record_havoc(reason, node)
        h = Havoc.new(reason: reason, node_class: node.class.name, line: node.location.start_line)
        @havocs << h
        h
      end

      #: (Prism::Node?) -> String?
      def constant_name(node)
        return node.slice.delete_prefix("::") if node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

        nil
      end

      #: (Prism::Node?) -> String?
      def literal_sym_or_str(node)
        return node.unescaped if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)

        nil
      end

      #: (Prism::Node?, Array[String]) -> Data
      def translate_node(node, nesting)
        return Lit.new(ty: :nil) if node.nil?

        case node
        when Prism::ProgramNode
          translate_node(node.statements, nesting)
        when Prism::StatementsNode
          Seq.new(exprs: node.body.map { |child| translate_node(child, nesting) })
        when Prism::ClassNode
          translate_class(node, nesting)
        when Prism::ModuleNode
          translate_module(node, nesting)
        when Prism::DefNode
          if node.receiver
            if node.receiver.is_a?(Prism::SelfNode) && !nesting.empty?
              # Singleton method on self inside a class/module body (Lemma 3).
              translate_body(node, nesting)
            else
              record_havoc("singleton_def:#{node.name}", node)
            end
          else
            translate_body(node, nesting)
          end
        when Prism::AliasMethodNode
          new_n = literal_sym_or_str(node.new_name)
          old_n = literal_sym_or_str(node.old_name)
          if new_n && old_n && !nesting.empty?
            @aliases << AliasDef.new(owner: nesting.join("::"), new_name: new_n, old_name: old_n)
            Lit.new(ty: :nil)
          else
            record_havoc("dynamic_alias", node)
          end
        when Prism::ConstantWriteNode
          rhs = translate_node(node.value, nesting)
          target = constant_name(node.value)
          full_name = (nesting + [node.name.to_s]).join("::")
          # A computed value can also be a class or module. Equality of
          # A and B alone would still not merge A::Child with B::Child.
          if (!target && @namespace_paths.include?(full_name)) ||
             @namespace_paths.any? { |name| name.start_with?("#{full_name}::") }
            return record_havoc("unresolved_namespace", node)
          end
          if target
            if !literal_parent?(node.value) || shadowed_reference?(node.value.slice, nesting)
              return record_havoc("unresolved_namespace", node.value)
            end
            @const_aliases << ConstAlias.new(name: full_name, target: target)
          end
          rhs
        when Prism::InstanceVariableReadNode
          IvarRead.new(name: node.name.to_s)
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode,
             Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode
          rhs = translate_node(node.value, nesting)
          # A sequence used to collect writes need not end in the value
          # Ruby stores. Compound operators also store the operation result.
          if node.is_a?(Prism::InstanceVariableOperatorWriteNode) || !value_exact?(node.value)
            rhs = Seq.new(exprs: [rhs, Lit.new(ty: :unknown)])
          end
          IvarWrite.new(name: node.name.to_s, rhs: wrap_given(node, node.name.to_s, rhs))
        when Prism::IntegerNode
          Lit.new(ty: :int)
        when Prism::FloatNode
          Lit.new(ty: :Float)
        when Prism::StringNode
          Lit.new(ty: :str)
        when Prism::SymbolNode
          Lit.new(ty: :sym)
        when Prism::TrueNode, Prism::FalseNode
          Lit.new(ty: :bool)
        when Prism::NilNode
          Lit.new(ty: :nil)
        when Prism::ArrayNode
          Seq.new(exprs: node.elements.map { |e| translate_node(e, nesting) } + [Lit.new(ty: :array)])
        when Prism::HashNode, Prism::KeywordHashNode
          Seq.new(exprs: node.elements.map { |e| translate_node(e, nesting) } + [Lit.new(ty: :hash)])
        when Prism::AssocNode
          Seq.new(exprs: [translate_node(node.key, nesting), translate_node(node.value, nesting)])
        when Prism::RangeNode
          Seq.new(exprs: [translate_node(node.left, nesting), translate_node(node.right, nesting), Lit.new(ty: :range)])
        when Prism::RegularExpressionNode
          Lit.new(ty: :Regexp)
        when Prism::LocalVariableReadNode, Prism::ConstantReadNode, Prism::SelfNode
          Lit.new(ty: :unknown)
        when Prism::ConstantPathNode
          # The namespace expression runs before lookup and can write fields.
          value = Lit.new(ty: :unknown)
          node.parent ? Seq.new(exprs: [translate_node(node.parent, nesting), value]) : value
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode,
             Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
          translate_node(node.value, nesting)
        when Prism::EmbeddedStatementsNode
          translate_node(node.statements, nesting)
        when Prism::ParenthesesNode
          translate_node(node.body, nesting)
        when Prism::IfNode, Prism::UnlessNode
          Branch.new(
            cond: translate_node(node.predicate, nesting),
            then_branch: translate_node(node.statements, nesting),
            else_branch: translate_node(node.is_a?(Prism::IfNode) ? node.subsequent : node.else_clause, nesting)
          )
        when Prism::ElseNode
          translate_node(node.statements, nesting)
        when Prism::CaseNode
          exprs = [translate_node(node.predicate, nesting)]
          node.conditions.each { |c| exprs << translate_node(c, nesting) }
          exprs << translate_node(node.else_clause, nesting) if node.else_clause
          Seq.new(exprs: exprs)
        when Prism::WhenNode
          exprs = node.conditions.map { |c| translate_node(c, nesting) }
          exprs << translate_node(node.statements, nesting)
          Seq.new(exprs: exprs)
        when Prism::WhileNode, Prism::UntilNode
          Loop.new(
            cond: translate_node(node.predicate, nesting),
            body: translate_node(node.statements, nesting)
          )
        when Prism::AndNode, Prism::OrNode
          Seq.new(exprs: [translate_node(node.left, nesting), translate_node(node.right, nesting)])
        when Prism::BeginNode
          exprs = [translate_node(node.statements, nesting)]
          exprs << translate_node(node.rescue_clause, nesting) if node.rescue_clause
          exprs << translate_node(node.else_clause, nesting) if node.else_clause
          exprs << translate_node(node.ensure_clause, nesting) if node.ensure_clause
          Seq.new(exprs: exprs)
        when Prism::RescueNode
          # Exception expressions run before binding the caught value.
          # Keep every clause, including writes in the matcher and target.
          Seq.new(exprs: node.compact_child_nodes.map { |child| translate_node(child, nesting) })
        when Prism::EnsureNode
          translate_node(node.statements, nesting)
        when Prism::RescueModifierNode
          Branch.new(
            cond: Lit.new(ty: :bool),
            then_branch: translate_node(node.expression, nesting),
            else_branch: translate_node(node.rescue_expression, nesting)
          )
        when Prism::ReturnNode, Prism::BreakNode, Prism::NextNode
          translate_node(node.arguments, nesting)
        when Prism::ArgumentsNode
          Seq.new(exprs: node.arguments.map { |a| translate_node(a, nesting) })
        when Prism::BlockNode
          translate_body(node, nesting)
        when Prism::CallNode
          translate_call(node, nesting)
        when Prism::SuperNode, Prism::ForwardingSuperNode, Prism::YieldNode
          arguments = node.is_a?(Prism::ForwardingSuperNode) ? nil : node.arguments
          args = arguments&.arguments.to_a.map { |a| translate_node(a, nesting) }
          block = node.is_a?(Prism::YieldNode) ? nil : node.block
          blk = block ? translate_node(block, nesting) : nil
          Call.new(recv: nil, name: node.class.name.split("::").last, args: args, blk: blk)
        when Prism::MultiWriteNode
          exprs = [translate_node(node.value, nesting)]
          targets = node.lefts + [node.rest].compact + node.rights
          targets.each { |t| exprs << translate_node(t, nesting) }
          Seq.new(exprs: exprs)
        when Prism::InstanceVariableTargetNode
          IvarWrite.new(name: node.name.to_s, rhs: Lit.new(ty: :unknown))
        when Prism::LocalVariableTargetNode
          Lit.new(ty: :nil)
        when Prism::CallTargetNode
          # Multiple assignment and rescue binding invoke a setter with
          # an extracted value whose type we have not established.
          receiver = translate_node(node.receiver, nesting)
          base = node.name.to_s.delete_suffix("=")
          return receiver unless @all_attr_writer_names.include?(base)

          write = IvarWrite.new(name: "@#{base}", rhs: Lit.new(ty: :unknown))
          return Seq.new(exprs: [receiver, write]) if node.receiver.is_a?(Prism::SelfNode)

          @foreign_attr_writes[base] << write
          receiver
        when Prism::BlockArgumentNode
          node.expression ? translate_node(node.expression, nesting) : Lit.new(ty: :nil)
        when Prism::LambdaNode
          translate_body(node, nesting)
        when Prism::ItLocalVariableReadNode, Prism::ItParametersNode, Prism::NumberedReferenceReadNode
          Lit.new(ty: :unknown)
        when Prism::SplatNode
          node.expression ? translate_node(node.expression, nesting) : Lit.new(ty: :nil)
        when Prism::AssocSplatNode
          node.value ? translate_node(node.value, nesting) : Lit.new(ty: :nil)
        when Prism::ImplicitNode
          translate_node(node.value, nesting)
        when Prism::DefinedNode
          translate_node(node.value, nesting)
        when Prism::InterpolatedStringNode, Prism::InterpolatedRegularExpressionNode, Prism::InterpolatedSymbolNode
          parts = node.parts.map do |part|
            value = translate_node(part, nesting)
            next value if part.is_a?(Prism::StringNode)

            # Interpolation evaluates the expression before implicit to_s.
            conversion = record_havoc("implicit_string_conversion", part)
            Seq.new(exprs: [value, conversion])
          end
          kind = if node.is_a?(Prism::InterpolatedStringNode)
                   :str
                 elsif node.is_a?(Prism::InterpolatedSymbolNode)
                   :sym
                 else
                   :Regexp
                 end
          Seq.new(exprs: parts + [Lit.new(ty: kind)])
        when Prism::SingletonClassNode
          if node.expression.is_a?(Prism::SelfNode) && !nesting.empty?
            # Methods inside `class << self` are class singleton methods, not instance methods
            # on `c`, so their `@x = ...` writes target the Class object, not instances of `c`.
            # Visit definitions for aliases, foreign writes and global havoc,
            # just as for def self.m. Exclude their class-object stores.
            stmts = node.body.is_a?(Prism::StatementsNode) ? node.body.body : [node.body].compact
            stmts.each { |stmt| translate_node(stmt, nesting) if stmt.is_a?(Prism::DefNode) }
            non_defs = stmts.reject { |s| s.is_a?(Prism::DefNode) }
            non_defs.empty? ? Lit.new(ty: :nil) : Seq.new(exprs: non_defs.map { |s| translate_node(s, nesting) })
          else
            record_havoc("singleton_class", node)
          end
        when Prism::CallOrWriteNode, Prism::CallOperatorWriteNode
          recv = translate_node(node.receiver, nesting)
          val = translate_node(node.value, nesting)
          base = node.write_name.to_s.delete_suffix("=")
          if @all_attr_writer_names.include?(base)
            w = IvarWrite.new(name: "@#{base}", rhs: Lit.new(ty: :unknown))
            if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
              Seq.new(exprs: [recv, val, w])
            else
              @foreign_attr_writes[base] << w
              Seq.new(exprs: [recv, val])
            end
          else
            Seq.new(exprs: [recv, val])
          end
        when Prism::IndexOrWriteNode, Prism::IndexOperatorWriteNode
          exprs = [translate_node(node.receiver, nesting)]
          exprs << translate_node(node.arguments, nesting) if node.arguments
          exprs << translate_node(node.value, nesting)
          Seq.new(exprs: exprs)
        when Prism::ParametersNode, Prism::BlockParametersNode,
             Prism::RequiredParameterNode, Prism::OptionalParameterNode,
             Prism::RestParameterNode, Prism::RequiredKeywordParameterNode,
             Prism::OptionalKeywordParameterNode, Prism::KeywordRestParameterNode,
             Prism::BlockParameterNode
          Lit.new(ty: :nil)
        else
          record_havoc("unhandled_node:#{node.class.name}", node)
        end
      end

      # Default expressions run only for omitted arguments. Include both
      # paths for writes and leave the body's value last on normal return.
      #: (Prism::DefNode | Prism::BlockNode | Prism::LambdaNode, Array[String]) -> Data
      def translate_body(node, nesting)
        parameters = node.parameters
        parameters = parameters.parameters if parameters.is_a?(Prism::BlockParametersNode)
        defaults = [] #: Array[Data]
        if parameters.is_a?(Prism::ParametersNode)
          parameters.compact_child_nodes.each do |param|
            next unless param.is_a?(Prism::OptionalParameterNode) || param.is_a?(Prism::OptionalKeywordParameterNode)

            defaults << Branch.new(cond: Lit.new(ty: :bool), then_branch: translate_node(param.value, nesting),
                                   else_branch: Lit.new(ty: :nil))
          end
        end
        body = translate_node(node.body, nesting)
        defaults.empty? ? body : Seq.new(exprs: defaults + [body])
      end

      def collect_body_names(node, owner)
        return unless node.is_a?(Prism::Node)
        return if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)

        if node.is_a?(Prism::CallNode) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
          (node.arguments&.arguments || []).each do |a|
            n = literal_sym_or_str(a)
            @body_names[owner] << n if n
          end
        end
        node.compact_child_nodes.each { |c| collect_body_names(c, owner) }
      end

      # An omitted argument can run a block which returns from the
      # enclosing method before any statement of its body executes.
      #: (Prism::DefNode) -> bool
      def exact_method_result?(node)
        value_exact?(node.body) && !node.parameters&.breadth_first_search { |child| child.is_a?(Prism::ReturnNode) }
      end

      # Whether every node of a method body is one whose translation keeps its
      # value; a nil body returns nil, as Ruby does.
      def value_exact?(node)
        return true if node.nil?
        return false unless VALUE_EXACT_NODES.include?(node.class)
        return false if node.is_a?(Prism::CallNode) && (node.safe_navigation? || VALUE_INEXACT_CALLS.include?(node.name) || node.block)

        node.compact_child_nodes.all? { |child| value_exact?(child) }
      end

      #: (untyped) -> bool
      def literal_parent?(node)
        return true if node.is_a?(Prism::ConstantReadNode)
        return false unless node.is_a?(Prism::ConstantPathNode)

        node.full_name == node.slice && !node.slice.delete_prefix("::").start_with?("Object::")
      rescue Prism::ConstantPathNode::DynamicPartsInConstantPathError
        false
      end

      # A leading :: fixes only the first lookup. Each later component
      # can be inherited until a direct definition shadows it. A source
      # inventory alone cannot establish what existed at that instant.
      #: (String, Array[String]) -> bool
      def shadowed_reference?(path, nesting)
        parts = path.delete_prefix("::").split("::")
        parts.each_with_index.any? do |part, index|
          next false if index.zero? && (path.start_with?("::") || nesting.empty?)

          expected = parts.take(index + 1).join("::")
          @defined_constants.any? { |name| name != expected && name.end_with?("::#{part}") }
        end
      end

      def translate_class(node, nesting)
        raw_path = node.constant_path.slice
        prefix = raw_path.rpartition("::").first
        if !prefix.empty? && shadowed_reference?(prefix, nesting)
          record_havoc("unresolved_namespace", node.constant_path)
        end
        inner = raw_path.start_with?("::") ? [raw_path.delete_prefix("::")] : nesting + [raw_path]
        name = inner.join("::")
        parent = node.superclass
        superclass = parent&.slice&.delete_prefix("::")
        # The reach table accepts a literal constant path. A source
        # expression such as (Cart) is not itself the name of a class.
        if parent && (!literal_parent?(parent) || shadowed_reference?(parent.slice, nesting))
          record_havoc("unresolved_superclass", parent)
        end
        methods = [] #: Array[MethodDef]
        singleton_methods = [] #: Array[MethodDef]
        body_exprs = [] #: Array[Data]

        stmts = node.body.is_a?(Prism::StatementsNode) ? node.body.body : [node.body].compact
        stmts.each do |child|
          if child.is_a?(Prism::DefNode) && child.receiver.nil?
            methods << MethodDef.new(name: child.name.to_s, body: translate_body(child, inner))
            @exact_results << [name, child.name.to_s] if exact_method_result?(child)
          elsif child.is_a?(Prism::DefNode) && child.receiver.is_a?(Prism::SelfNode)
            singleton_methods << MethodDef.new(name: child.name.to_s, body: translate_body(child, inner))
          else
            collect_body_names(child, name)
            body_exprs << translate_node(child, inner)
          end
        end

        @classes << ClassDef.new(
          name: name,
          superclass: superclass,
          methods: methods,
          singleton_methods: singleton_methods,
          body_exprs: body_exprs
        )
        Lit.new(ty: :nil)
      end

      def translate_module(node, nesting)
        raw_path = node.constant_path.slice
        prefix = raw_path.rpartition("::").first
        if !prefix.empty? && shadowed_reference?(prefix, nesting)
          record_havoc("unresolved_namespace", node.constant_path)
        end
        inner = raw_path.start_with?("::") ? [raw_path.delete_prefix("::")] : nesting + [raw_path]
        name = inner.join("::")
        methods = [] #: Array[MethodDef]
        singleton_methods = [] #: Array[MethodDef]
        body_exprs = [] #: Array[Data]

        stmts = node.body.is_a?(Prism::StatementsNode) ? node.body.body : [node.body].compact
        stmts.each do |child|
          if child.is_a?(Prism::DefNode) && child.receiver.nil?
            methods << MethodDef.new(name: child.name.to_s, body: translate_body(child, inner))
            @exact_results << [name, child.name.to_s] if exact_method_result?(child)
          elsif child.is_a?(Prism::DefNode) && child.receiver.is_a?(Prism::SelfNode)
            singleton_methods << MethodDef.new(name: child.name.to_s, body: translate_body(child, inner))
          else
            collect_body_names(child, name)
            body_exprs << translate_node(child, inner)
          end
        end

        @modules << ModuleDef.new(
          name: name,
          methods: methods,
          singleton_methods: singleton_methods,
          body_exprs: body_exprs
        )
        Lit.new(ty: :nil)
      end

      def translate_call(node, nesting)
        # Special forms below do not model yielding. An override can
        # execute the block and perform writes on the original receiver.
        if node.block && (VALUE_INEXACT_CALLS.include?(node.name) || node.name.to_s.end_with?("="))
          return record_havoc("unverified_yield", node)
        end

        # Enumerable can dispatch a method named by an argument. A second
        # argument selects the method form even with a literal block.
        if %i[reduce inject].include?(node.name)
          inputs = node.arguments&.arguments.to_a
          if !node.block.is_a?(Prism::BlockNode) || inputs.size > 1 || inputs.any? { |a| a.is_a?(Prism::SplatNode) }
            return record_havoc("method_fold", node)
          end
        end

        # Reflection calls are genuinely capable of writing arbitrary ivars and
        # remain Havoc regardless of active hypotheses.
        if REFLECTION_CALLS.include?(node.name)
          return record_havoc("reflection_call:#{node.name}", node)
        end

        # Dynamic send: a computed-name send with extra arguments or a block can
        # invoke arbitrary writers or reflection and remains Havoc regardless of
        # hypotheses. A 1-arg computed send with no block can only invoke a
        # 0-arg method: app defs' writes are already counted, and library 0-arg
        # methods are covered by H_lib_ivar_frame when hypotheses are enabled.
        if SEND_CALLS.include?(node.name)
          arg_nodes = node.arguments&.arguments.to_a
          # A single syntax node may forward the method name plus values.
          argument = arg_nodes.first
          expands = argument.is_a?(Prism::SplatNode) || argument.is_a?(Prism::ForwardingArgumentsNode) ||
                    argument.is_a?(Prism::KeywordHashNode)
          if arg_nodes.size == 1 && !expands && node.block.nil? && !@hypotheses.empty?
            recv = node.receiver ? translate_node(node.receiver, nesting) : nil
            args = arg_nodes.map { |a| translate_node(a, nesting) }
            return Ext.new(hyps: ["H_lib_ivar_frame"], recv: recv, args: args, blk: nil)
          end
          return record_havoc("dynamic_send:#{node.name}", node)
        end

        # Lemma 2: literal include/prepend/extend with constant argument(s).
        if MIXIN_CALLS.include?(node.name)
          args = node.arguments&.arguments.to_a
          # Validate both ends of a mixin edge before dropping leading ::.
          references = args.dup
          references << node.receiver if node.receiver && !node.receiver.is_a?(Prism::SelfNode)
          references.each do |ref|
            next unless constant_name(ref)
            next if literal_parent?(ref) && !shadowed_reference?(ref.slice, nesting)

            return record_havoc("unresolved_namespace", ref)
          end
          targets = args.map { |a| constant_name(a) }
          host = if (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && !nesting.empty?
                   nesting.join("::")
                 elsif node.name != :extend
                   constant_name(node.receiver)
                 end
          if host && !targets.empty? && targets.all?
            targets.each { |t| @mixins << Mixin.new(host: host, kind: node.name, target: t) }
            return Lit.new(ty: :nil)
          end
          if host
            arg_exprs = args.map { |a| translate_node(a, nesting) }
            ha = HavocAt.new(
              host: host,
              reason: "dynamic_call:#{node.name}",
              node_class: node.class.name,
              line: node.location.start_line
            )
            return Seq.new(exprs: arg_exprs + [ha])
          end
          return record_havoc("dynamic_call:#{node.name}", node)
        end

        # Lemma 5: literal alias_method with symbol/string names.
        if node.name == :alias_method
          args = node.arguments&.arguments.to_a
          if (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && !nesting.empty? && args.size == 2
            new_n = literal_sym_or_str(args[0])
            old_n = literal_sym_or_str(args[1])
            if new_n && old_n
              @aliases << AliasDef.new(owner: nesting.join("::"), new_name: new_n, old_name: old_n)
              return Lit.new(ty: :nil)
            end
          end
          return record_havoc("dynamic_call:alias_method", node)
        end

        # attr_writer / attr_accessor declarations in class/module bodies.
        if (node.name == :attr_writer || node.name == :attr_accessor) &&
           (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && !nesting.empty?
          args = node.arguments&.arguments.to_a
          if !args.empty? && args.all? { |a| literal_sym_or_str(a) }
            return Lit.new(ty: :nil)
          end
        end

        # Calls to an attr_writer/attr_accessor setter (`self.foo = v` or `obj.foo = v`).
        if node.name.to_s.end_with?("=")
          base = node.name.to_s.delete_suffix("=")
          if @all_attr_writer_names.include?(base)
            recv = node.receiver ? translate_node(node.receiver, nesting) : nil
            args = node.arguments&.arguments.to_a.map { |a| translate_node(a, nesting) }
            argument = node.arguments&.arguments&.first
            rhs = if args.one? && value_exact?(argument)
                    args.fetch(0)
                  else
                    Seq.new(exprs: args + [Lit.new(ty: :unknown)])
                  end
            write = IvarWrite.new(name: "@#{base}", rhs: rhs)
            if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
              # A setter may dispatch to an override. Keep the possible
              # write without asserting that a direct store just occurred.
              effect = Branch.new(cond: Lit.new(ty: :bool), then_branch: write, else_branch: Lit.new(ty: :unknown))
              # Ruby assignment syntax itself returns its RHS. Only repeat
              # a literal tag, never the expression evaluating an argument.
              return Seq.new(exprs: [effect, rhs]) if node.attribute_write? && rhs.is_a?(Lit)

              return effect
            else
              @foreign_attr_writes[base] << write
              # A skipped setter yields nil. Keep argument effects on the
              # taken path without treating the RHS as the call result.
              result = if node.safe_navigation?
                         Branch.new(cond: Lit.new(ty: :bool), then_branch: rhs, else_branch: Lit.new(ty: :nil))
                       elsif node.attribute_write?
                         rhs
                       else
                         Seq.new(exprs: [rhs, Lit.new(ty: :unknown)])
                       end
              return Seq.new(exprs: [recv, result].compact)
            end
          end
        end

        # A same-named method elsewhere does not establish which method
        # this receiver runs. Check reflective operations before that shortcut.
        if (reason = core_meta_reason(node))
          return record_havoc(reason, node)
        end

        unless @defined_methods.include?(node.name) || SAFE_CORE_METHODS.include?(node.name)
          if @hypotheses.empty?
            return record_havoc("unlisted_call:#{node.name}", node)
          end

          recv = node.receiver ? translate_node(node.receiver, nesting) : nil
          args = node.arguments&.arguments.to_a.map { |a| translate_node(a, nesting) }
          blk = node.block ? translate_node(node.block, nesting) : nil
          hyps = @rails_generated.include?(node.name.to_s) ? ["H_rails_generated"] : ["H_lib_ivar_frame"]
          hyps << "H_lib_block_self" if blk && contains_ivar_write?(blk)
          return Ext.new(hyps: hyps, recv: recv, args: args, blk: blk)
        end

        recv = node.receiver ? translate_node(node.receiver, nesting) : nil
        args = node.arguments&.arguments.to_a.map { |a| translate_node(a, nesting) }
        blk = node.block ? translate_node(node.block, nesting) : nil
        Call.new(recv: recv, name: node.name.to_s, args: args, blk: blk)
      end

      # Why a call outside the program is the app's own metaprogramming
      # rather than a library call a hypothesis covers, or nil.
      def core_meta_reason(node)
        name = node.name
        recv_const = node.receiver ? constant_name(node.receiver) : nil
        if DESERIALIZE_CALLS.include?(name) && DESERIALIZERS.include?(recv_const.to_s.split("::").first)
          return "deserialize:#{recv_const}.#{name}"
        end
        return nil unless CORE_META_CALLS.include?(name)

        # A callable made from one literal name that is neither
        # metaprogramming nor a send calls that method, which the program or
        # a hypothesis already accounts for.
        if %i[method public_method singleton_method instance_method public_instance_method].include?(name)
          args = node.arguments&.arguments.to_a
          lit = args.size == 1 ? literal_sym_or_str(args.first) : nil
          return nil if lit && !meta_name?(lit.to_sym)
        end
        if name == :to_proc && node.receiver.is_a?(Prism::SymbolNode)
          return nil unless meta_name?(node.receiver.unescaped.to_sym)
        end
        "core_meta:#{name}"
      end

      def indirect_dispatch?(name)
        CORE_META_CALLS.include?(name) || REFLECTION_CALLS.include?(name) || SEND_CALLS.include?(name) ||
          MIXIN_CALLS.include?(name) || %i[reduce inject alias_method attr_reader].include?(name)
      end

      def meta_name?(name)
        indirect_dispatch?(name) || name.to_s.end_with?("=")
      end

      def contains_ivar_write?(expr)
        case expr
        when IvarWrite then true
        when Seq then expr.exprs.any? { |e| contains_ivar_write?(e) }
        when Branch
          contains_ivar_write?(expr.cond) ||
            contains_ivar_write?(expr.then_branch) ||
            contains_ivar_write?(expr.else_branch)
        when Loop
          contains_ivar_write?(expr.cond) || contains_ivar_write?(expr.body)
        when Call, Ext
          (expr.recv && contains_ivar_write?(expr.recv)) ||
            expr.args.any? { |a| contains_ivar_write?(a) } ||
            (expr.blk && contains_ivar_write?(expr.blk))
        else
          false
        end
      end
    end
  end
end
