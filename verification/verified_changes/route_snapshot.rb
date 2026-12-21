# frozen_string_literal: true

require_relative "resource_projection"

module VerifiedChanges
  class RouteSnapshot < ResourceProjection
    def self.table(routes, controller, key, filter, names)
      return unless routes
      return unless routes.all? do |r|
        r.dispatcher? && (r.parts & %i[controller action]).empty? &&
          r.defaults[:controller].is_a?(String) && r.defaults[:action].is_a?(String)
      end
      relevant = routes.select { _1.defaults[:controller] == controller }.group_by { _1.defaults[:action] }
      actions = case filter
                when :only then names
                when :all then relevant.keys
                else return
                end
      actions.uniq.sort.map do |action|
        rows = relevant.fetch(action, []).map do |r|
          [[r.verb.to_s, r.path.spec.to_s], paths([r], controller, action, key).fetch(0)]
        end
        [action, rows.sort]
      end
    end

    def self.encode(table, ids)
      entries = table.map do |action, rows|
        items = rows.map do |identity, shape|
          tag = { scalar: ".scalar", other: ".other" }.fetch(shape)
          "(#{ids[identity] ||= ids.size}, #{tag})"
        end
        "(#{ids[action] ||= ids.size}, [#{items.join(', ')}])"
      end
      "[#{entries.join(', ')}]"
    end

    def self.check_pairs(pairs, recheck: false)
      return [] if pairs.empty?
      code = +"import RouteRecheck\nopen RouteSnapshot RouteRecheck\n"
      verdicts = pairs.each_with_index.map do |(source, live), i|
        ids = {}
        before = encode(source || [], ids)
        after = live ? "(some #{encode(live, ids)})" : "none"
        if recheck
          original = source ? "(some #{before})" : "none"
          result = if !live then :unavailable
                   elsif live.empty? || live.any? { |_, rows| rows.empty? || rows.any? { _1.last != :scalar } }
                     :insufficient
                   elsif source == live then :reused
                   else :renewed
                   end
          code << "def proof#{i} := accepted #{original} #{after}\n"
          code << "example : review #{original} #{after} = .#{result} := by decide\n"
          next result
        end
        status = if !source then :unsupported
                 elsif !live then :unavailable
                 elsif source.map(&:first) != live.map(&:first) then :actions
                 elsif source != live then :alternatives
                 elsif source.empty? || source.any? { |_, rows| rows.empty? || rows.any? { _1.last != :scalar } }
                   :insufficient
                 else :reusable
                 end
        code << "def verdict#{i} := checked #{before} #{after}\n"
        code << "example : reuse #{before} #{after} = #{status == :reusable} := by decide\n"
        status
      end
      Constructor.verify(code, models: ReaderContracts::MODELS + %w[CallbackRoot FinderCallback RouteCapture RouteFamily ResourceProjection RouteSnapshot RouteRecheck])
      verdicts
    end

    def self.audit(root, live: nil, recheck: false)
      source = routes(File.read(File.join(root, "config/routes.rb")))
      pairs = []
      each_request(root) do |*args|
        pairs << [table(source, *args), table(live, *args)]
      end
      { app: File.basename(root), reads: pairs.size, results: check_pairs(pairs, recheck: recheck).tally }
    end
  end
end

puts JSON.pretty_generate(ARGV.map { VerifiedChanges::RouteSnapshot.audit(_1) }) if $PROGRAM_NAME == __FILE__
