# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "trees"

module Sigfactory
  # What a project with no Rails app says in its text, where sigfactory
  # runs none of its code: the switches config/sigfactory.rb sets, and the
  # standard libraries the project can call. Pure: texts in, values out. It
  # knows Prism and nothing of Steep, files, or Rails.
  module Plain
    # The switches config/sigfactory.rb can set for such a project, each
    # off by default. Reflect turns check_db on for a booted app, which says
    # what a migration stands on; a text alone does not say it.
    SWITCHES = %w[infer_types check_templates check_tests check_db check_scripts].freeze #: Array[String]

    # The switches that sigfactory once named otherwise, which still work
    # under the old name, each with the name it has now.
    RENAMED = { "types_from_bodies" => "infer_types" }.freeze #: Hash[String, String]

    # The switches a config sets by an old name.
    # @rbs text: String
    #: (String) -> Array[String]
    def self.renamed(text) = RENAMED.keys.select { |name| text.match?(/^\s*Sigfactory\.#{name}\s*=/) }

    # The config's text cannot be read without running it.
    class Unreadable < StandardError; end

    # The switches the config sets, by name. A statement that sets one
    # must give true or false as written: any other value is only known by
    # running it, and the project's code is never run. Other statements,
    # such as an attribute type, are for the models of a Rails app, which a
    # plain project has none of.
    # @rbs text: String?
    #: (String?) -> Hash[String, bool]
    def self.switches(text)
      found = SWITCHES.to_h { [_1, false] }
      return found unless text

      result = Trees.parse(text)
      raise Unreadable, "config/sigfactory.rb does not parse: #{result.errors.first&.message}" unless result.success?

      result.value.statements.body.each do |node|
        next unless node.is_a?(Prism::CallNode) && node.name.end_with?("=") && Outline.written(node.receiver) == "Sigfactory"

        name = node.name.to_s.delete_suffix("=")
        name = RENAMED.fetch(name, name)
        next unless SWITCHES.include?(name)

        value = node.arguments&.arguments&.first
        unless value.is_a?(Prism::TrueNode) || value.is_a?(Prism::FalseNode)
          raise Unreadable, "config/sigfactory.rb:#{node.location.start_line}: #{name} takes true or false as written, because sigfactory does not run a project's code"
        end

        found[name] = value.is_a?(Prism::TrueNode)
      end
      found
    end

    # The switches that the config's own statements set to true or false as
    # written, for a caller that asks the booted app after: one that is set in
    # another way is left out.
    # @rbs text: String?
    #: (String?) -> Hash[Symbol, bool]
    def self.written(text)
      found = {} #: Hash[Symbol, bool]
      Trees.parse(text || "").value.statements.body.each do |node|
        next unless node.is_a?(Prism::CallNode) && node.name.end_with?("=") && Outline.written(node.receiver) == "Sigfactory"

        name = node.name.to_s.delete_suffix("=")
        name = RENAMED.fetch(name, name)
        value = node.arguments&.arguments&.first
        next unless SWITCHES.include?(name)

        found.delete(name.to_sym)
        found[name.to_sym] = value.is_a?(Prism::TrueNode) if value.is_a?(Prism::TrueNode) || value.is_a?(Prism::FalseNode)
      end
      found
    end

    # The premises config/sigfactory.rb says do not hold in the app, each
    # with its line: the sentences of `Sigfactory.does_not_hold`, which a
    # person copies from `sigfactory assumed`. A sentence must be written
    # as a string literal, because sigfactory reads the config without
    # running it, in a Rails app as in a plain project.
    # @rbs text: String?
    #: (String?) -> Array[[Integer, String]]
    def self.withdrawn(text)
      return [] unless text&.include?("does_not_hold")

      result = Trees.parse(text)
      raise Unreadable, "config/sigfactory.rb does not parse: #{result.errors.first&.message}" unless result.success?

      result.value.statements.body.flat_map do |node| #$ [Integer, String]
        next [] unless node.is_a?(Prism::CallNode) && node.name == :does_not_hold && Outline.written(node.receiver) == "Sigfactory"

        given = node.arguments&.arguments || []
        strings = given.filter_map { _1.unescaped if _1.is_a?(Prism::StringNode) }
        if given.empty? || strings.size != given.size
          raise Unreadable, "config/sigfactory.rb:#{node.location.start_line}: does_not_hold takes the sentences of sigfactory assumed as written, because sigfactory does not run the config to read them"
        end

        strings.map { [node.location.start_line, _1] } #: Array[[Integer, String]]
      end
    end

    # The version of `Sigfactory.check_migrations_after`, or nil where the
    # config sets none. It changes only what the check lists, so it is read
    # from the text and is no fact of the app. It must be a number written at
    # the top of the file: anywhere else, only a run of the config says
    # whether the line counts.
    # @rbs text: String?
    #: (String?) -> Integer?
    def self.migrations_after(text)
      return unless text&.include?("check_migrations_after")

      result = Trees.parse(text)
      raise Unreadable, "config/sigfactory.rb does not parse: #{result.errors.first&.message}" unless result.success?

      top = result.value.statements.body
      found = nil #: Integer?
      queue = [*top] #: Array[Prism::Node]
      while (node = queue.shift)
        queue.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode) && node.name == :check_migrations_after= && Outline.written(node.receiver)&.delete_prefix("::") == "Sigfactory"

        value = node.arguments&.arguments&.first
        unless value.is_a?(Prism::IntegerNode) && top.include?(node)
          raise Unreadable, "config/sigfactory.rb:#{node.location.start_line}: check_migrations_after takes the version of a migration, a number written out at the top of the file, because sigfactory does not run the config to read it"
        end

        found = value.value
      end
      found
    end

    # Of the standard libraries asked about, the ones the project can call:
    # one that a checked file requires by a literal name, and one that is a
    # gem of the lock. A feature's name is every folder above its file and
    # the file, joined as RBS joins them, as Reflect asks a booted app, so
    # `require "net/http"` names net and net-http.
    # @rbs texts: Array[String]
    # @rbs lock: String?
    # @rbs asked: Array[String]
    #: (Array[String], String?, Array[String]) -> Array[String]
    def self.libraries(texts, lock, asked)
      named = Set.new #: Set[String]
      texts.each do |text|
        next unless text.include?("require")

        result = Trees.parse(text)
        next unless result.success?

        required(result.value).each do |feature|
          parts = feature.split("/")
          (1..parts.size).each { named << parts.take(_1).join("-") }
        end
      end
      named.merge(gems(lock)) if lock
      asked.select { named.include?(_1) }
    end

    # The literal names a tree passes to require, anywhere in it.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.required(node)
      found = [] #: Array[String]
      queue = [node] #: Array[Prism::Node]
      while (current = queue.pop)
        if current.is_a?(Prism::CallNode) && current.name == :require && current.receiver.nil?
          argument = current.arguments&.arguments&.first
          found << argument.unescaped if argument.is_a?(Prism::StringNode) && current.arguments&.arguments&.size == 1
        end
        queue.concat(current.compact_child_nodes)
      end
      found
    end

    # The names of the gems a lock holds: each line four spaces in, under
    # a specs list, as Bundler writes it.
    # @rbs lock: String
    #: (String) -> Array[String]
    def self.gems(lock) = lock.scan(/^    ([A-Za-z0-9_.-]+) \(/).flatten.uniq
  end
end
