# frozen_string_literal: true
# rbs_inline: enabled

require "pathname"
require "rbs"
require_relative "../declarations"
require_relative "overloads"

module Sigfactory
  # What signature texts say of the overloads of a method that a call
  # reached, for a checker whose document names the method and not its
  # overloads. Whether the overloads that a call can reach return one type
  # decides whether an untyped argument may have picked another result than
  # the one that comes (Overloads.agree?).
  #
  # It answers only where one member of one declaration gives the whole
  # method: a method that several declarations write, or one that ends in
  # `| ...`, may hold an overload that stands elsewhere. Return types are
  # compared as written, so two names of one type count as two, which only
  # keeps a doubt.
  #
  # It reads RBS and knows no checker and no files. The caller gives the
  # texts under their names, and one whose text did not change is not read
  # again, since the rounds ask after each time they write.
  class DeclaredOverloads
    # A declaration's keyword and the name behind it, which RBS lets a
    # comment or a line come before. The name is looked at and not taken,
    # since a comment above a declaration may end with one of the words.
    DECLARED = /\b(?:class|module|interface)(?=(?:\s|#[^\n]*\n)+((?:::)?[^\s:\[<(#]+(?:::[^\s:\[<(#]+)*))/ #: Regexp

    # The members that give a method with one type.
    ATTRIBUTES = [::RBS::AST::Members::AttrReader, ::RBS::AST::Members::AttrWriter, ::RBS::AST::Members::AttrAccessor].freeze #: Array[untyped]

    # @rbs @texts: Hash[String, String]
    # @rbs @named: Hash[String, [String, Set[String]]]
    # @rbs @files: Hash[String, Array[String]]
    # @rbs @read: Hash[String, [String, Hash[String, Array[untyped]]]]
    # @rbs @overloads: Hash[String, Array[Overloads::Overload]?]
    # @rbs @aliased: Hash[Symbol, bool]
    # @rbs @absent: Hash[String, bool]

    #: () -> void
    def initialize
      @texts = {}
      @named = {}
      @files = {}
      @read = {}
      @overloads = {}
      @aliased = {}
      @absent = {}
    end

    # A run asks about a few classes and the libraries' signatures hold
    # thousands, so a text is parsed once a call names a class that the text
    # writes behind a keyword.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> self
    def read(texts)
      return self if texts == @texts

      @texts = texts
      @named = texts.to_h { |name, text| [name, @named[name]&.first == text ? @named.fetch(name) : [text, names_in(text)]] }
      @files = {}
      @named.each { |name, (_text, found)| found.each { (@files[_1] ||= []) << name } }
      @overloads = {}
      @aliased = {}
      @absent = {}
      self
    end

    # Whether every overload of each method that the call can reach returns
    # the same type. A name that no text settles does not agree.
    # @rbs names: Array[String]
    # @rbs shapes: Array[Overloads::Call]
    #: (Array[String], Array[Overloads::Call]) -> bool
    def agree?(names, shapes)
      !names.empty? && names.all? do |name|
        overloads = of(name)
        !overloads.nil? && shapes.all? { Overloads.agree?(overloads, Overloads.taken(name, _1)) }
      end
    end

    # What the methods that a call reached give, one type a method, as the
    # texts write it, and "instance" for a `new` that RBS makes of initialize.
    # nil where two overloads that the call can reach give two types, where one
    # has type variables of its own, or where no text settles a method.
    # @rbs names: Array[String]
    # @rbs shapes: Array[Overloads::Call]
    #: (Array[String], Array[Overloads::Call]) -> Array[String]?
    def returns(names, shapes)
      return if names.empty?

      found = names.map do |name|
        own = members(name)
        next "instance" if name.end_with?("#initialize") || (name.end_with?(".new") && own.nil? && members("#{name.delete_suffix(".new")}#initialize"))

        member = own&.first
        next member.type.to_s if own&.size == 1 && ATTRIBUTES.any? { member.is_a?(_1) }

        reached = (of(name) || []).select { |overload| shapes.any? { Overloads.reachable?(overload, Overloads.taken(name, _1)) } }.map(&:returns).uniq
        reached.first if reached.size == 1 && !reached.fetch(0).start_with?(Overloads::GENERIC)
      end
      found.compact.uniq if found.none?(&:nil?)
    end

    # The texts that write the class or module of a method as a call names
    # it: the ones whose declarations can hold the method.
    # @rbs name: String
    #: (String) -> Array[String]
    def files_of(name) = @files.fetch(name[/\A(.+?)[#.]/, 1].to_s.split("::").last.to_s, []).select { parsed(_1).key?(name) }

    # The overloads of a method as a call names it ("::Shop#price",
    # "::Shop.new"), nil where the texts do not settle them.
    # @rbs name: String
    #: (String) -> Array[Overloads::Overload]?
    def of(name)
      return @overloads[name] if @overloads.key?(name)

      @overloads[name] = overloads(name)
    end

    # A different overload cannot supply a method absent from every
    # signature if all of them return known core types. A return of untyped
    # would accept any name, so do not infer absence through type variables,
    # aliases or unresolved declarations. Attribute writers have an implicit
    # equals sign and constructors can be implicit too.
    # @rbs name: String
    # @rbs missing: String
    #: (String, String) -> bool
    def absent_on_results?(name, missing)
      return false unless missing.match?(/\A[a-z_][a-zA-Z0-9_]*[!?]?\z/) && missing != "new"

      definitions = members(name)
      return false unless definitions && definitions.size == 1

      member = definitions.first
      return false unless member.is_a?(::RBS::AST::Members::MethodDefinition) && !member.overloading?
      # An unknown class name is also a ClassInstance in the syntax tree,
      # but can become untyped when the checker reads the declaration.
      known = member.overloads.all? do |overload|
        type = overload.method_type.type.return_type
        type.is_a?(::RBS::Types::ClassInstance) && type.to_s.match?(/\A(?:::)?(?:Integer|Float|String|Symbol)\z/) &&
          !aliased?(type.name.name)
      end
      return false unless known

      @absent.fetch(missing) { @absent[missing] = @texts.each_value.none? { _1.include?(missing) } }
    end

    private

    # Even String can mean a nested alias whose target is unknown.
    # @rbs name: Symbol
    #: (Symbol) -> bool
    def aliased?(name)
      return @aliased.fetch(name) if @aliased.key?(name)

      @aliased[name] = @files.fetch(name.to_s, []).any? do |file|
        pending = Declarations.kept(file, @texts.fetch(file))
        pending.any? do |decl|
          case decl
          when ::RBS::AST::Declarations::ClassAlias, ::RBS::AST::Declarations::ModuleAlias
            decl.new_name.name == name
          when ::RBS::AST::Declarations::Class, ::RBS::AST::Declarations::Module
            decl.each_decl { pending << _1 }
            false
          end
        end
      end
    end

    # @rbs name: String
    # @rbs seen: Array[String]
    #: (String, ?Array[String]) -> Array[Overloads::Overload]?
    def overloads(name, seen = [])
      members = members(name)
      # Ruby's own `new` takes what initialize takes and gives the object.
      members ||= members("#{name.delete_suffix(".new")}#initialize") if name.end_with?(".new")
      return if members.nil? || members.size != 1

      member = members.first
      if member.is_a?(::RBS::AST::Members::Alias)
        return if seen.include?(name)

        mark = member.kind == :singleton ? "." : "#"
        return overloads("#{name.rpartition(mark).first}#{mark}#{member.old_name}", [*seen, name])
      end
      # An attribute is one method with one type.
      return [] unless member.is_a?(::RBS::AST::Members::MethodDefinition)
      return if member.overloading?

      member.overloads.each_with_index.map { |overload, index| value(overload.method_type, index) }
    end

    # @rbs method_type: untyped
    # @rbs index: Integer
    #: (untyped, Integer) -> Overloads::Overload
    def value(method_type, index)
      function = method_type.type
      returns = method_type.type_params.empty? ? function.return_type.to_s : "#{Overloads::GENERIC} #{index}>"
      block = method_type.block && (method_type.block.required ? "required" : "optional")
      unless function.is_a?(::RBS::Types::Function)
        return Overloads::Overload.new(required: 0, optional: 0, rest: true, required_keywords: [], optional_keywords: [], rest_keywords: true,
                                       block: block, returns: returns, any: true, yields: Overloads.yields(method_type))
      end

      Overloads::Overload.new(
        required: function.required_positionals.size + function.trailing_positionals.size,
        optional: function.optional_positionals.size, rest: !function.rest_positionals.nil?,
        required_keywords: function.required_keywords.keys.map(&:to_s), optional_keywords: function.optional_keywords.keys.map(&:to_s),
        rest_keywords: !function.rest_keywords.nil?, block: block, returns: returns, any: false, yields: Overloads.yields(method_type)
      )
    end

    # Every member that the texts give a method, nil for none.
    # @rbs name: String
    #: (String) -> Array[untyped]?
    def members(name)
      owner = name[/\A(.+?)[#.]/, 1].to_s
      found = @files.fetch(owner.split("::").last.to_s, []).flat_map { |file| parsed(file).fetch(name, []) }
      found unless found.empty?
    end

    # @rbs file: String
    #: (String) -> Hash[String, Array[untyped]]
    def parsed(file)
      text = @texts.fetch(file)
      held = @read[file]
      return held.last if held && held.first == text

      members_of(file, text).tap { @read[file] = [text, _1] }
    end

    # The last part of each name that a keyword of a declaration stands in
    # front of. One in a comment counts too, and costs a parse alone.
    # @rbs text: String
    #: (String) -> Set[String]
    def names_in(text) = text.scan(DECLARED).to_set { |(name)| name.to_s.split("::").last.to_s }

    # Each method that a text declares, under the name a call gives it.
    # @rbs name: String
    # @rbs text: String
    #: (String, String) -> Hash[String, Array[untyped]]
    def members_of(name, text)
      found = {} #: Hash[String, Array[untyped]]
      Declarations.kept(name, text).each { walk(_1, "::", found) }
      found
    end

    # @rbs decl: untyped
    # @rbs namespace: String
    # @rbs found: Hash[String, Array[untyped]]
    #: (untyped, String, Hash[String, Array[untyped]]) -> void
    def walk(decl, namespace, found)
      return unless decl.respond_to?(:members)

      written = decl.name.to_s
      owner = written.start_with?("::") ? written : "#{namespace}#{written}"
      decl.members.each do |member|
        case member
        when ::RBS::AST::Members::MethodDefinition then add(found, owner, member.kind, member.name, member)
        when ::RBS::AST::Members::Alias then add(found, owner, member.kind, member.new_name, member)
        when ::RBS::AST::Members::AttrReader then add(found, owner, member.kind, member.name, member)
        when ::RBS::AST::Members::AttrWriter then add(found, owner, member.kind, "#{member.name}=", member)
        when ::RBS::AST::Members::AttrAccessor
          add(found, owner, member.kind, member.name, member)
          add(found, owner, member.kind, "#{member.name}=", member)
        else walk(member, "#{owner}::", found)
        end
      end
    end

    # @rbs found: Hash[String, Array[untyped]]
    # @rbs owner: String
    # @rbs kind: Symbol
    # @rbs method: Symbol | String
    # @rbs member: untyped
    #: (Hash[String, Array[untyped]], String, Symbol, Symbol | String, untyped) -> void
    def add(found, owner, kind, method, member)
      marks = { instance: ["#"], singleton: ["."], singleton_instance: ["#", "."] }.fetch(kind)
      marks.each { (found["#{owner}#{_1}#{method}"] ||= []) << member }
    end
  end
end
