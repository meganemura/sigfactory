# frozen_string_literal: true

require "json"
require_relative "../lean/handler_source"

module RailsHandlers
  PARTS = %w[actioncable actionmailbox actionmailer actionpack actiontext actionview activejob
    activemodel activerecord activestorage activesupport railties].freeze

  TEMPLATE = Prism.parse(<<~RUBY).value.statements.body.first
    def method_missing(method, ...)
      if delegate.respond_to?(method)
        delegate.public_send(method, ...)
      else
        super
      end
    end
  RUBY

  def self.run(version)
    files = PARTS.flat_map do |part|
      root = if File.directory?(version)
        File.join(version, part)
      else
        Gem::Specification.find_by_name(part, version).full_gem_path
      end
      paths = Dir[File.join(root, "lib/**/*.rb")]
      raise "missing #{part}" if paths.empty?
      paths
    end
    rows = files.flat_map do |file|
      parsed = Prism.parse_file(file)
      raise "parse failed #{file}" unless parsed.success?
      nodes = [parsed.value]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes.grep(Prism::DefNode).select { _1.name == :method_missing }
    end
    groups = rows.map do |row|
      next :guard if HandlerSource.extract(row.slice)
      nodes = [row.body].compact
      nodes.each do |n|
        next if %i[def_node class_node module_node singleton_class_node].include?(n.type)
        nodes.concat(n.compact_child_nodes)
      end
      next :no_super_syntax unless nodes.any? { %i[super_node forwarding_super_node].include?(_1.type) }
      next :respond_to if nodes.grep(Prism::CallNode).any? { _1.name == :respond_to? }
      :other_super
    end
    {files: files.size, definitions: rows.size, groups: groups.tally, delegate_templates: rows.count { TEMPLATE === _1 }}
  end
end
ARGV.each { puts JSON.generate(RailsHandlers.run(_1)) } if $PROGRAM_NAME == __FILE__
