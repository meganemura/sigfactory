# frozen_string_literal: true
# rbs_inline: enabled

require_relative "../outline"

module Sigfactory
  # Pure: the outlines and what the booted app says of the superclasses and
  # the mixins in, the same outlines out, with each superclass and mixin that
  # Ruby finds through the ancestors of a class written by its full name.
  # In `class Till < Shelf; include Keeps`, Keeps is Shelf::Keeps where no
  # text around the class holds one. The writes of such a module are on the
  # class's objects, so a name taken for one at the top would leave them out.
  # Signatures.resolve stays the reader of the names around a class, which
  # Ruby tries first. It knows nothing of Prism, files, or Rails.
  class InheritedNames
    # @rbs @parts: Hash[String, Array[Outline::Namespace]]
    # @rbs @above: Hash[String, Array[String]]
    # @rbs @known: ^(String) -> bool
    # @rbs @found: Hash[String, Array[String]]

    # @rbs outlines: Array[Outline::Namespace]
    # @rbs known: ^(String) -> bool
    # @rbs above: Hash[String, Array[String]] -- what each class of the booted app has right above it, nearest first
    #: (Array[Outline::Namespace], ^(String) -> bool, ?Hash[String, Array[String]]) -> Array[Outline::Namespace]
    def self.written(outlines, known, above = {}) = new(outlines, known, above).written(outlines)

    # @rbs outlines: Array[Outline::Namespace]
    # @rbs known: ^(String) -> bool
    # @rbs above: Hash[String, Array[String]]
    #: (Array[Outline::Namespace], ^(String) -> bool, Hash[String, Array[String]]) -> void
    def initialize(outlines, known, above)
      @parts = outlines.group_by(&:name)
      @above = above
      @known = known
      @found = {}
    end

    # @rbs outlines: Array[Outline::Namespace]
    #: (Array[Outline::Namespace]) -> Array[Outline::Namespace]
    def written(outlines)
      outlines.map do |outline|
        parent = outline.superclass
        outline.with(superclass: parent && full(parent, outline.name), includes: outline.includes.map { full(_1) }, extends: outline.extends.map { full(_1) })
      end
    end

    private

    # The reference by its full name where an ancestor holds a part of it,
    # else as written. The class that a superclass is written for does not
    # exist yet, so it is passed over (Signatures.parent_of).
    # @rbs reference: Outline::Reference
    # @rbs making: String?
    #: (Outline::Reference, ?String?) -> Outline::Reference
    def full(reference, making = nil)
      head, *rest = reference.path.delete_prefix("::").split("::")
      return reference if head.nil? || reference.path.end_with?("]")

      name = reference.nesting.map { "#{_1}::#{head}" }.find { _1 != making && @known.call(_1) } unless reference.path.start_with?("::")
      inherited = nil #: String?
      # Ruby looks through the ancestors of the innermost class alone.
      inherited = held(reference.nesting.first, head, making) if name.nil? && !reference.path.start_with?("::") && reference.nesting.first
      name ||= inherited || head
      rest.each do |part|
        beside = "#{name}::#{part}"
        above = held(name, part, making) unless @known.call(beside)
        inherited ||= above
        name = above || beside
      end
      inherited ? reference.with(path: "::#{name}") : reference
    end

    # @rbs owner: String
    # @rbs part: String
    # @rbs making: String?
    #: (String, String, String?) -> String?
    def held(owner, part, making) = ancestors(owner).map { "#{_1}::#{part}" }.find { _1 != making && @known.call(_1) }

    # What is above a class or a module, nearest first. A name that is
    # being read is above nothing yet, as in a class that includes a module
    # of its own superclass.
    # @rbs name: String
    #: (String) -> Array[String]
    def ancestors(name)
      @found.fetch(name) do
        parts = @parts.fetch(name, [])
        @found[name] = []
        @found[name] = @above.fetch(name, []).flat_map { lineage(_1) }.uniq
        parent = parts.filter_map(&:superclass).first
        @found[name] = @found.fetch(name) | lineage(plain(parent, name)) if parent
        # An include may name a module that the superclass holds, and the
        # last one included is the nearest.
        parts.flat_map(&:includes).each { |mixin| @found[name] = lineage(plain(mixin)) | @found.fetch(name) }
        @found.fetch(name)
      end
    end

    # @rbs name: String
    #: (String) -> Array[String]
    def lineage(name) = [name, *ancestors(name)]

    # @rbs reference: Outline::Reference
    # @rbs making: String?
    #: (Outline::Reference, ?String?) -> String
    def plain(reference, making = nil)
      found = full(reference, making)
      Signatures.resolve(found, ->(name) { name != making && @known.call(name) }).delete_prefix("::")
    end
  end
end
