# frozen_string_literal: true

require_relative "route_capture"

module VerifiedChanges
  class RouteFamily < RouteCapture
    # Caller supplies a complete snapshot of ordinary Rails dispatcher routes.
    def self.paths(routes, controller, action, key)
      routes.filter_map do |route|
        defaults = route.defaults
        parts = route.parts
        next :other unless route.dispatcher? && defaults[:controller] && defaults[:action] &&
                           (parts & %i[controller action]).empty?
        next unless defaults.values_at(:controller, :action) == [controller, action]
        next :other if defaults.key?(key.to_sym) || parts.count(key.to_sym) != 1
        route.required_parts.include?(key.to_sym) ? :scalar : :other
      end
    end

    def self.check_families(families)
      code = +"import RouteFamily\nopen RouteFamily RouteCapture\n"
      results = families.each_with_index.map do |paths, i|
        list = paths.map { { scalar: ".scalar", other: ".other" }.fetch(_1) }.join(", ")
        ok = paths.any? && paths.all?(:scalar)
        code << "def criterion#{i} := RouteFamily.exact [#{list}]\n"
        code << "example : accepts [#{list}] = #{ok} := by decide\n"
        ok
      end
      Constructor.verify(code, models: ReaderContracts::MODELS + %w[CallbackRoot FinderCallback RouteCapture RouteFamily])
      results
    end

    def self.filters(root)
      groups = []
      measure(root) do |method, klass|
        next unless key(method)
        hooks = klass.body.body.grep(Prism::CallNode).filter_map { rule(_1) }
        matches = hooks.select { _1.first == method.name.to_s }
        groups << (matches.one? ? matches.first.last.first : :multiple)
      end
      { app: File.basename(root), pending: groups.size, filters: groups.tally }
    end
  end
end

puts JSON.pretty_generate(ARGV.map { VerifiedChanges::RouteFamily.filters(_1) }) if $PROGRAM_NAME == __FILE__
