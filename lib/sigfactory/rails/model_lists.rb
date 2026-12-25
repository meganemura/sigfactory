# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # The models that some text lists together, many at once:
  # `[Order, Customer, ...].each { |model| model.all.select(:id) }`. The type
  # of `model.all` is a union of all their relations, and a checker joins the
  # overloads of a method over a union in every combination, so two that may
  # take the same arguments make 2^n of them. Each overload that a query
  # gains then costs such a loop minutes and gigabytes, and Signatures leaves
  # it out for these models.
  #
  # This guards the time of a check and no type: a union that comes about in
  # another way is only slow.
  #
  # Pure: the texts and the names of the models in, each listed model with
  # the first place out. Knows Prism and nothing of files, Rails, or Steep.
  module ModelLists
    # With 10 models, `select` with its key first adds 0.2 s to a check; with
    # 12 it adds 3 s, and with 16 it does not end in a minute.
    MANY = 10 #: Integer

    # Whether a text may hold a list that starts with a constant, so that
    # few files are parsed.
    LISTS = /\[\s*(?:#[^\n]*\n\s*)*(?:::)?[A-Z]/ #: Regexp

    # @rbs texts: Hash[String, String]
    # @rbs models: Array[String]
    #: (Hash[String, String], Array[String]) -> Hash[String, String]
    def self.found(texts, models)
      return {} if models.size <= MANY

      found = {} #: Hash[String, String]
      texts.each do |path, text|
        next unless text.scrub.match?(LISTS)

        nodes = [Trees.parse(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          next unless node.is_a?(Prism::ArrayNode) && node.elements.size > MANY

          listed = node.elements.flat_map { |one| named(one, models) }
          listed.each { found[_1] ||= "#{path}:#{node.location.start_line}" } if listed.size > MANY
        end
      end
      found
    end

    # The models a constant may name: the name as it is written, or the end
    # of a longer one, since the nesting is not read.
    # @rbs node: Prism::Node
    # @rbs models: Array[String]
    #: (Prism::Node, Array[String]) -> Array[String]
    def self.named(node, models)
      return [] unless node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

      name = node.slice.delete_prefix("::")
      models.select { _1 == name || _1.end_with?("::#{name}") }
    end
    private_class_method :named
  end
end
