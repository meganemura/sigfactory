# frozen_string_literal: true

require_relative "helper_contract"

module Chain
  class HelperMapping < HelperContract
    OWNER = "Devise::Controllers::Helpers"

    def self.proposals(routes, modules)
      calls = ResponseRoute.nodes(routes).grep(Prism::CallNode).select { _1.name == :devise_for }
      return [] unless calls.one?
      draw = routes.statements.body.grep(Prism::CallNode).select do |node|
        node.name == :draw && node.receiver&.slice&.end_with?(".routes")
      end
      return [] unless draw.one?
      call = body(draw.first).find { _1.name == :devise_for }
      return [] unless call && !call.block
      opts = options(call)
      args = call.arguments&.arguments || []
      return [] unless opts && (opts.keys - %w[skip controllers]).empty?
      return [] unless args.size == (opts.empty? ? 1 : 2) && args.first.is_a?(Prism::SymbolNode)
      plural = args.first.unescaped
      return [] unless plural.match?(/\A[a-z]+s\z/) && !plural.end_with?("ies", "ss")
      singular = plural.delete_suffix("s")
      model = singular.capitalize
      ancestors = modules.dig(model, "objects") || []
      return [] unless modules.dig(model, "class") && ancestors.include?("Devise::Models::Authenticatable") &&
                       ancestors.include?("ActiveRecord::Base")
      name = "current_#{singular}"
      source = modules.dig(OWNER, "methods", name)
      return [] unless source.is_a?(Array) && source[0].is_a?(String) &&
                       source[0].end_with?("/devise/controllers/helpers.rb") && source[2] == name
      [[[OWNER, name.to_sym], "::#{model}"]]
    end

    def mapped(tree, routes, modules, reference)
      proposals = HelperMapping.proposals(routes, modules)
      contracts(tree, routes, modules, reference, proposals: proposals).map do |counts|
        helper = proposals.first.first.last
        writes = defs.flat_map do |key, bodies|
          next [] if key[1]
          bodies.flat_map do |body|
            ResponseRoute.nodes(body).select do |node|
              node.class.name.match?(/InstanceVariable.*(?:Write|Target)Node/) && node.name.to_s == "@#{helper}"
            end.map { key.first.delete_prefix("::") }
          end
        end
        receivers = modules.values.select { _1["class"] && _1["objects"]&.include?(OWNER) }
        counts.merge(cache_writes: writes.size, overlapping: writes.count { |k| receivers.any? { _1["objects"].include?(k) } })
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each_slice(2) do |root, project|
    scan = Chain::HelperMapping.new.initialize_mode([:branch, :short_circuit])
    tree = Prism.parse(Input.read(root)).value
    scan.scan(tree)
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    p scan.mapped(tree, Prism.parse_file(File.join(root, "config/routes.rb")).value, modules, inventory(project))
  end
end
