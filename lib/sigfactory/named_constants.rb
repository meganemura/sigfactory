# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # Which constant a call of `new` is written on, where the checker has no
  # type for that constant: a class of a gem with no signature, or
  # JbuilderTemplate, which the Ruby of each jbuilder template builds. Such a
  # call may pass its arguments to any initialize of the app, so one of them
  # kept every parameter of every initialize untyped.
  #
  # It is no class of the app where no class statement of the app has that last
  # name, no text gives a constant of that name a value, and no symbol or string
  # of a text spells it, which a computed call of const_set may take. The last
  # name alone decides, so the nesting that Ruby looks the constant up in does
  # not count.
  #
  # Pure: texts and names in, a type of the receiver out. It knows Prism, and
  # nothing of the checker, files, or Rails.
  class NamedConstants
    CLASS = /\bclass\s+(?:::)?(?:\w+\s*::\s*)*([A-Z]\w*)/ #: Regexp

    # Active Support's old names, which it gives a class from const_missing.
    OLD_NAMES = "DeprecatedConstantAccessor" #: String

    # @rbs @texts: Hash[String, String]
    # @rbs @renamed: Set[String]?
    # @rbs @classes: Set[String]
    # @rbs @every: Hash[String, String]
    # @rbs @apart: Hash[String, bool]
    # @rbs @built: Hash[String, Hash[Integer, Array[String?]]]

    # @rbs texts: Hash[String, String] -- the texts by path, a template as the Ruby its handler wrote
    # @rbs every: Hash[String, String] -- those, and each other text of the app
    # @rbs renamed: Set[String]? -- the constants the texts give a value, nil where one may be of any name (Elsewhere.renamed)
    # @rbs classes: Array[String] -- the app's classes and modules, as the booted app and the texts name them
    #: (Hash[String, String], Hash[String, String], Set[String]?, Array[String]) -> void
    def initialize(texts, every, renamed, classes)
      @texts = texts
      @every = every
      @apart = {}
      @renamed = every.each_value.any? { _1.include?(OLD_NAMES) } ? nil : renamed
      written = every.each_value.flat_map { |text| text.scrub.scan(CLASS).flatten } #: Array[String]
      @classes = (written + classes.map { _1.split("::").last.to_s }).to_set
      @built = {}
    end

    # The call with the class it builds as the type of its receiver, or the
    # call as it is.
    # @rbs call: Parameters::Call
    #: (Parameters::Call) -> Parameters::Call
    def building(call)
      return call if @renamed.nil? || call.name != "new" || call.kind == "typed" || call.receiver != "const"
      return call unless call.receiver_type.nil? || Parameters::ANY.include?(call.receiver_type)

      names = (@built[call.path] ||= read(@texts.fetch(call.path, ""))).fetch(call.line, [])
      # Several on one line cannot be told apart, so each has to be such a one.
      return call if names.empty? || !names.all? { _1 && apart?(_1.split("::").last.to_s) }

      call.with(receiver_type: "singleton(::#{names.first})")
    end

    private

    # Whether a constant of this last name can hold no class of the app.
    # @rbs name: String
    #: (String) -> bool
    def apart?(name)
      found = @apart[name]
      return found unless found.nil?

      # In a list of words, a symbol, a string, or the text of an eval.
      spelled = /(?<!:):#{name}\b|["'][^"'\n]*\b#{name}\b|%[wWiI]\W[^\n]*\b#{name}\b|\b#{name}\s*(?:\|\||&&)?=(?![=~>])/
      @apart[name] = !@classes.include?(name) && !@renamed&.include?(name) && @every.each_value.none? { |text| text.include?(name) && text.scrub.match?(spelled) }
    end

    # The constants that `new` is written on, by each line the checker may
    # give the call: the one it starts on and the one of its name. nil stands
    # for a constant of a value, as `box::Item`.
    # @rbs text: String
    #: (String) -> Hash[Integer, Array[String?]]
    def read(text)
      found = {} #: Hash[Integer, Array[String?]]
      nodes = [Prism.parse(text).value] #: Array[Prism::Node]
      while (node = nodes.pop)
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode) && node.name == :new

        receiver = node.receiver
        name = case receiver
        when Prism::ConstantReadNode then receiver.name.to_s
        when Prism::ConstantPathNode then path(receiver)
        else next
        end
        [node.location.start_line, node.message_loc&.start_line].compact.uniq.each { |line| (found[line] ||= []) << name }
      end
      found
    end

    # @rbs node: Prism::ConstantPathNode
    #: (Prism::ConstantPathNode) -> String?
    def path(node)
      node.full_name.delete_prefix("::")
    rescue Prism::ConstantPathNode::DynamicPartsInConstantPathError, Prism::ConstantPathNode::MissingNodesInConstantPathError
      nil
    end
  end
end
