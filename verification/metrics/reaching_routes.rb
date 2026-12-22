# frozen_string_literal: true

# Run in an isolated Rails runner. Mutate copied route facts only.
require_relative "../../lib/sigfactory/reflect"
require_relative "../../lib/sigfactory/route_reach"

module CaptureReach
  def held(summary, observed, views, direct:)
    @inputs = [summary, observed, views, direct]
    super
  end

  attr_reader :inputs
end

reach = Sigfactory::RouteReach
reach.singleton_class.prepend(CaptureReach)
owner, method_name, key = ARGV
rows = Sigfactory::Reflect::RouteSegments.read(File.realpath(Rails.root))
summary, observed, views, direct = reach.inputs
raise "reflection unavailable" unless observed
select_reads = lambda do |facts|
  reach.held(summary, facts, views, direct: direct).fetch(owner).select do |r|
    r.fetch("method") == method_name && r.fetch("key") == key
  end
end
base = select_reads.call(observed)
raise "missing or refused reads" if base.empty? || base.any? { |r| r.fetch("reason") }
raise "no emitted key" unless rows.any? { |r| r.fetch("controller") == owner && r.fetch("names").split(" | ").include?(":#{key}") }
routes = observed.fetch("routes")
hits = []
routes.each_with_index do |route, i|
  next unless route.fetch("required").include?(key)
  copy = routes.dup
  copy[i] = route.merge("required" => route.fetch("required") - [key])
  changed = select_reads.call(observed.merge("routes" => copy))
  raise "site drift" unless changed.map { _1.fetch("line") } == base.map { _1.fetch("line") }
  count = changed.count { _1.fetch("reason") }
  hits << [i, route.fetch("class"), route.fetch("action"), count] if count.positive?
end
# Reflection folds identical rows, including verbs. Count main router separately.
raw = Rails.application.routes.routes.select do |route|
  next false unless route.dispatcher? && route.defaults[:controller]
  klass = "#{route.defaults[:controller].camelize}Controller".safe_constantize
  hits.any? { |_, name, action, _| name == klass&.name && action == route.defaults[:action].to_s }
end
raise "missing required key" unless raw.all? { |r| r.required_parts.map(&:to_s).include?(key) }
puts JSON.generate(reads: base.size, routes: routes.size, hits: hits, main_router_rows: raw.size)
