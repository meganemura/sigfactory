# frozen_string_literal: true

require "digest"
require_relative "unions"
require_relative "../input"

module Chain
  class Permit < Contracts
    OWNER = "ActionController::Parameters"
    SOURCE = "action_controller/metal/strong_parameters.rb"
    REVISIONS = {
      "4966d4dd0032e6b10a235fa9628080139801787757db6d70539ba64dd70ed0f5" => :direct,
      "08a79375445d37fabc78157876c37913f5b3851f70816b014f89d425cfffc883" => :self_send
    }.freeze

    def build
      @paths = Hash.new { |h, k| h[k] = [] }
      super
    end

    def edge(target, kind, key, expr, requires = [])
      count = sites.size
      result = super
      if expr.is_a?(Prism::CallNode) && expr.name == :permit && sites.size == count + 1 && sites.last[2].zero?
        input = graph.rows.fetch(target).last.source
        recv = expr.receiver
        path = if plain?(recv, :params)
                 :params
               elsif plain?(recv, :require) && plain?(recv.receiver, :params)
                 :required
               else
                 :other
               end
        @paths[input] << path
      end
      result
    end

    def plain?(node, name)
      node.is_a?(Prism::CallNode) && node.name == name && !node.block && !node.safe_navigation? &&
        (name != :params || (!node.receiver && !node.arguments))
    end

    def report
      rows = Unions.new(self).rows
      used = rows.values.reduce(Set.new) { |set, (keys, _)| set | keys }
      paths = @paths.slice(*used.to_a)
      counts = paths.values.map { |values| values.uniq.one? ? values.first : :mixed }.tally
      { inputs: paths.size, sites: paths.values.sum(&:size), paths: counts,
        full: rows.values.count { |keys, _| keys.all? { paths.key?(_1) } },
        pure: rows.values.count { |keys, fixed| fixed.empty? && keys.all? { paths.key?(_1) } } }
    end

    SAMPLE = [OWNER, *%w[FalseClass String Integer Float TrueClass Array Hash NilClass]].freeze

    def self.route(modules, klass)
      chain = modules.dig(klass, "objects")
      return :unknown unless chain&.any?
      fallback = nil
      chain.each do |owner|
        entries = modules.dig(owner, "methods")
        return :unknown unless entries
        return owner == OWNER ? :parameters : :alternative if entries.key?("permit")
        fallback ||= [owner, entries["method_missing"]] if entries.key?("method_missing")
      end
      fallback == ["BasicObject", 0] ? :default_missing : :unknown
    end

    def self.audit(project, source)
      revision = REVISIONS.fetch(Digest::SHA256.file(source).hexdigest)
      modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
      methods = revision == :direct ? %w[permit permit_filters] : %w[permit permit_filters permit!]
      lines = File.readlines(source)
      checks = methods.to_h do |name|
        hit = nil
        modules.fetch(OWNER).fetch("objects").each do |ancestor|
          entries = modules.dig(ancestor, "methods")
          break unless entries
          next unless entries.key?(name)
          hit = [ancestor, entries[name]]
          break
        end
        owner, loc = hit
        ok = owner == OWNER && loc.is_a?(Array) && loc[0].end_with?("/#{SOURCE}") &&
          loc[2] == name && lines.fetch(loc[1] - 1).strip.match?(/\Adef #{Regexp.escape(name)}(?:\(|\s|$)/)
        [name, !!ok]
      end
      classes = modules.select { |_, info| info["class"] }.keys
      { revision: revision, lookup: checks, sample: SAMPLE.map { route(modules, _1) }.tally,
        all: classes.map { route(modules, _1) }.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project, source = ARGV
  scan = Chain::Permit.new(:origin).initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(root)).value)
  scan.build
  p scan.report, Chain::Permit.audit(project, source)
end
