# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"

module Sigfactory
  # The defs that no controller answers with, since they stand in the body of
  # a class that none descends from, as a patch in an initializer does:
  #
  #   class PageCache
  #     module Quiet
  #       def cache(...) = super
  #     end
  #     prepend Quiet
  #   end
  #
  # A module in such a class counts with it where no text names the module
  # anywhere else, since another class could mix it in.
  #
  # It is pure: the trees and the names of the classes that controllers
  # descend from in, the places of the defs out. It knows Prism and nothing of
  # files.
  module ForeignDefs
    # What Rails puts above every controller, by the last name of each.
    ROOTS = %w[Base API Metal Object BasicObject].freeze #: Array[String]
    ENDS = %w[ActionController::Base ActionController::API ActionController::Metal ActionMailer::Base].freeze #: Array[String]

    # The last names of the controllers and of each class above them, nil
    # where the superclass of one is not known down to a class of Rails.
    # @rbs names: Array[String]
    # @rbs &superclass: (String) -> String?
    #: (Array[String]) { (String) -> String? } -> Set[String]?
    def self.hosts(names, &superclass)
      found = Set.new(ROOTS) #: Set[String]
      names.each do |name|
        seen = Set.new #: Set[String]
        klass = name.delete_prefix("::")
        until ENDS.include?(klass)
          return unless seen.add?(klass)

          found << klass.split("::").last.to_s
          above = superclass.call(klass) or return
          klass = above.delete_prefix("::")
        end
      end
      found
    end

    # The defs, each by its path and its offset.
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs hosts: Set[String]?
    #: (Hash[String, Prism::Node], Set[String]?) -> Set[[String, Integer]]
    def self.places(trees, hosts)
      found = Set.new #: Set[[String, Integer]]
      return found unless hosts

      named = Hash.new { |all, name| all[name] = [] } #: Hash[String, Array[[String, Integer]]]
      written = Set.new #: Set[String]
      classes = [] #: Array[[String, Prism::ClassNode]]
      trees.each do |path, tree|
        nodes = [tree] #: Array[Prism::Node]
        nodes.each do |node|
          case node
          when Prism::ConstantReadNode, Prism::ConstantPathNode then named[node.name.to_s] << [path, node.location.start_offset]
          when Prism::StringNode, Prism::SymbolNode then node.unescaped.scrub.scan(/\b[A-Z]\w*/) { |one| named[one.to_s] << [path, node.location.start_offset] }
          when Prism::ConstantWriteNode, Prism::ConstantTargetNode, Prism::ConstantOrWriteNode, Prism::ConstantPathTargetNode then written << node.name.to_s
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode then written << node.target.name.to_s
          when Prism::ClassNode then classes << [path, node]
          end
          nodes.concat(node.compact_child_nodes)
        end
      end
      classes.each do |path, node|
        name = node.constant_path.slice.split("::").last.to_s
        next if hosts.include?(name) || written.include?(name) || name.match?(/Controller|Mailer/)

        around = (node.location.start_offset...node.location.end_offset)
        within(node, path, found) { |inner| !written.include?(inner) && named[inner].all? { |at, offset| at == path && around.cover?(offset) } }
      end
      found
    end

    # Takes the defs of a body: a block or a def in it may run on any object.
    # @rbs body: Prism::ClassNode | Prism::ModuleNode
    # @rbs path: String
    # @rbs found: Set[[String, Integer]]
    # @rbs &own: (String) -> bool
    #: (Prism::ClassNode | Prism::ModuleNode, String, Set[[String, Integer]]) { (String) -> bool } -> void
    def self.within(body, path, found, &own)
      nodes = [body.body].compact #: Array[Prism::Node]
      while (node = nodes.pop)
        case node
        when Prism::DefNode then found << [path, node.location.start_offset] if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
        when Prism::ModuleNode then within(node, path, found, &own) if own.call(node.constant_path.slice.split("::").last.to_s)
        when Prism::ClassNode, Prism::BlockNode, Prism::LambdaNode then next
        when Prism::SingletonClassNode then nodes.concat(node.compact_child_nodes) if node.expression.is_a?(Prism::SelfNode)
        else nodes.concat(node.compact_child_nodes)
        end
      end
    end
    private_class_method :within
  end
end
