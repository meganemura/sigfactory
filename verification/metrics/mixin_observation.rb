# frozen_string_literal: true

require "digest"
require "json"
require_relative "mixin_path"

# Patch rows are filtered final names. They cannot identify the executed site.
class MixinObservation < MixinPath
  def initialize
    super
    @direct = {}
    @context = []
  end

  def visit(node, scopes)
    if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
      node.body&.body&.each { |stmt| @direct[stmt] = true } if node.body.is_a?(Prism::StatementsNode)
    end
    if node.is_a?(Prism::CallNode) && %i[include prepend extend].include?(node.name)
      node.arguments&.arguments&.each do |arg|
        next unless arg.is_a?(Prism::ConstantReadNode) || arg.is_a?(Prism::ConstantPathNode)

        direct = @direct[node] && node.receiver.nil? && scopes && scopes.first != ""
        @context << (direct ? [scopes.first.delete_suffix("::"), "#{node.name}s"] : nil)
      end
    end
    super
  end

  def compare(rows)
    raise unless @context.size == @sites.size

    results = []
    @sites.each_with_index do |(scopes, path), i|
      classify(scopes, path) do |key|
        owner, kind = @context[i]
        matches = rows.select { |row| row.fetch("name") == owner }
        results << if !owner
                     :indirect
                   elsif matches.empty?
                     :no_owner
                   elsif matches.any? { |row| row.fetch(kind).include?(key) }
                     :name_seen
                   else
                     :not_listed
                   end
      end
    end
    results.tally
  end

  def self.audit(root, facts)
    index = new
    inputs = facts.fetch("inputs").fetch("files")
    files = Dir.glob("{app,lib,config/initializers}/**/*.rb", base: root)
    raise "empty inventory" if files.empty?
    recorded = inputs.keys.grep(%r{\A(?:app|lib|config/initializers)/.*\.rb\z})
    raise "inventory changed" unless recorded.sort == files.sort

    files.each do |path|
      source = File.binread(File.join(root, path))
      raise "unmatched source" unless inputs.fetch(path) == Digest::SHA256.hexdigest(source)

      index.add(source)
    end
    [files.size, index.counts, index.compare(facts.fetch("patches"))]
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each { |root| p MixinObservation.audit(root, JSON.parse(File.read("#{root}/.sigfactory/facts.json"))) }
end
