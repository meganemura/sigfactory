# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../loaders"
require_relative "../trees"

module Sigfactory
  # The calls that stand on no controller, though the checker may know no
  # type for what they stand on, for a rename tool: `@hat.update` says
  # nothing of an action `update`. ControllerReach answers for each
  # receiver, and this says where an answer counts: of an instance method
  # whose owner is a controller or a module that only controllers hold, and
  # nowhere while a loader may build an object of any class from data, since
  # no text says then where a controller came from.
  #
  # It is no proof: ControllerReach takes for granted that no gem hands a
  # controller on (ControllerReach::PREMISE). So no type stands on it, and the
  # tool that reads the list has to say so.
  #
  # Pure: the texts, the reader of the receivers, and the owners in, the
  # calls by name and path out. It knows Prism and nothing of files, the
  # checker, or tydy.
  module ApartCalls
    # The owners that no code hands on, among them each one that could stand
    # for another: a leak of any object, or of a class that shares objects with
    # an owner, takes that owner away.
    # @rbs owners: Array[String]
    # @rbs leaks: Set[String]
    # @rbs related: ^(String?, String) -> bool
    #: (Array[String], Set[String], ^(String?, String) -> bool) -> Array[String]
    def self.held(owners, leaks, related)
      return [] if leaks.include?("*")

      owners.reject { |owner| leaks.any? { related.(_1, owner) } }
    end

    # The first text that lets a loader build an object of a class of the
    # app. words are the texts that are read as no code.
    # @rbs texts: Hash[String, String]
    # @rbs words: Hash[String, String]
    #: (Hash[String, String], Hash[String, String]) -> String?
    def self.loading(texts, words)
      spelled = texts.select { |_, text| text.scrub.match?(Loaders::MENTION) }
      found = words.find { |path, text| path.end_with?(".yml", ".yaml") ? text.scrub.match?(Loaders::TAG) : text.scrub.match?(Loaders::MENTION) }
      return found.first if found
      return if spelled.empty?

      owned = texts.each_value.map { Loaders.owned(Trees.parse(_1).value) }.reduce(Set.new, :|) #: Set[String?]
      spelled.find do |_, text|
        loaders = Loaders.new(owned)
        # Parents come first, as Loaders asks for them.
        nodes = [Trees.parse(text).value] #: Array[Prism::Node]
        nodes.any? do |node|
          nodes.concat(node.compact_child_nodes)
          loaders.builds?(node)
        end
      end&.first
    end

    # The calls of the names in a text, each by the line and the column, in
    # characters, where the call starts. Two calls of a name may start at one
    # place, as in `row.update.update`, and there each has to be apart.
    # @rbs text: String
    # @rbs names: Set[String]
    #: (String, Set[String]) { (Prism::Node) -> bool } -> Hash[String, Array[[Integer, Integer]]]
    def self.in_text(text, names)
      found = Hash.new { |hash, key| hash[key] = {} } #: Hash[String, Hash[[Integer, Integer], bool]]
      nodes = [Trees.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode) && names.include?(node.name.to_s)

        at = [node.location.start_line, node.location.start_character_column] #: [Integer, Integer]
        places = found[node.name.to_s]
        receiver = node.receiver
        places[at] = places.fetch(at, true) && !receiver.nil? && yield(receiver)
      end
      found.transform_values { |places| places.select { |_, apart| apart }.keys.sort }.reject { |_, places| places.empty? }
    end
  end
end
