# frozen_string_literal: true
# rbs_inline: enabled

require "pathname"
require "rbs"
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
    # @rbs @read: Hash[String, [String, Hash[String, Array[untyped]]]]
    # @rbs @members: Hash[String, Array[untyped]]
    # @rbs @overloads: Hash[String, Array[Overloads::Overload]?]

    #: () -> void
    def initialize
      @read = {}
      @members = {}
      @overloads = {}
    end

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> self
    def read(texts)
      return self if texts.size == @read.size && texts.all? { |name, text| @read[name]&.first == text }

      @read = texts.to_h { |name, text| [name, @read[name]&.first == text ? @read.fetch(name) : [text, members_of(name, text)]] }
      @overloads = {}
      @members = {}
      @read.each_value { |_text, members| members.each { |name, found| (@members[name] ||= []).concat(found) } }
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
        !overloads.nil? && shapes.all? { Overloads.agree?(overloads, _1) }
      end
    end

    # The overloads of a method as a call names it ("::Shop#price",
    # "::Shop.new"), nil where the texts do not settle them.
    # @rbs name: String
    #: (String) -> Array[Overloads::Overload]?
    def of(name)
      return @overloads[name] if @overloads.key?(name)

      @overloads[name] = overloads(name)
    end

    private

    # @rbs name: String
    # @rbs seen: Array[String]
    #: (String, ?Array[String]) -> Array[Overloads::Overload]?
    def overloads(name, seen = [])
      members = @members[name]
      # Ruby's own `new` takes what initialize takes and gives the object.
      members ||= @members["#{name.delete_suffix(".new")}#initialize"] if name.end_with?(".new")
      return unless members&.size == 1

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
                                       block: block, returns: returns, any: true, yields: Overloads.yields(method_type.block))
      end

      Overloads::Overload.new(
        required: function.required_positionals.size + function.trailing_positionals.size,
        optional: function.optional_positionals.size, rest: !function.rest_positionals.nil?,
        required_keywords: function.required_keywords.keys.map(&:to_s), optional_keywords: function.optional_keywords.keys.map(&:to_s),
        rest_keywords: !function.rest_keywords.nil?, block: block, returns: returns, any: false, yields: Overloads.yields(method_type.block)
      )
    end

    # Each method that a text declares, under the name a call gives it.
    # @rbs name: String
    # @rbs text: String
    #: (String, String) -> Hash[String, Array[untyped]]
    def members_of(name, text)
      found = {} #: Hash[String, Array[untyped]]
      _buffer, _directives, decls = ::RBS::Parser.parse_signature(::RBS::Buffer.new(name: Pathname(name), content: text))
      decls.each { walk(_1, "::", found) }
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
