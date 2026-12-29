# frozen_string_literal: true

require_relative "entry_limits"

module Chain
  class ViewLimits
    # Extract Ruby only. Never render a template. Reject whole files with
    # parse errors. This is a screen, not an exhaustive ERB parser.
    def self.calls(template)
      pieces = template.scan(/<%(?![%#])[-=]{0,2}(.*?)-?%>/m).flatten
      parsed = Prism.parse(pieces.join("\n"))
      return [] unless parsed.success?
      ResponseRoute.nodes(parsed.value).grep(Prism::CallNode)
    end

    def self.screen(root, ids)
      sites = Dir.glob(File.join(root, "app/views/**/*.erb")).flat_map do |path|
        next [] if File.symlink?(path) || path.include?("/vendor/")
        calls(File.read(path))
      end.group_by { _1.name.to_s }
      scan = Source.new
      scan.scan(Prism.parse(Input.read(root)).value)
      groups = {}
      scan.defs.each do |key, defs|
        params = defs.first.parameters
        next unless params
        params.requireds.each do |param|
          next unless param.respond_to?(:name)
          id = scan.parameter_id(key, param.name)
          next unless ids.include?(id)
          matches = sites.fetch(key.last, [])
          groups[id] = if matches.empty?
                         :no_parsed_call
                       elsif defs.one? && matches.any? { |c| Binding.match(params,c).is_a?(Hash) }
                         :compatible
                       else
                         :other_call
                       end
        end
      end
      raise "Missing parameter" unless groups.keys.to_set == ids.to_set
      groups
    end

    def self.split(data, roots)
      data.zip(roots).map do |row,root|
        ids = row.last.select { |_,v| v == :view_token }.keys
        [*row.take(5), screen(root, ids)]
      end
    end
  end
end
module Chain
  class ViewLimits
    # Even with all values available, charge one check per distinct message name across every
    # possible template send. Allow all formals to share that check.
    def self.paid(data, per_definition: false, stop: :no_visible_call)
      data.map do |graph, ids, extra, fees, missing, groups|
        copy = Graph.new
        copy.rows.merge!(graph.rows)
        reviews = fees.dup
        targets = groups.select { |_,kind| kind == :compatible }.keys
        targets.each do |id|
          name = id.split("#", 2).last.delete_prefix("self.").split("(", 2).first
          name = id.split("(", 2).first if per_definition
          fee = "review:view:" + name
          copy.add(fee, :review, stop: :outside) if reviews.add?(fee)
          edges = graph.rows.fetch(id)
          raise "Missing barrier" unless edges.any? { _1.stop == stop }
          copy.rows[id] = edges.reject { _1.stop == stop }
          copy.add(id, :gate, source: fee)
        end
        [copy, ids, extra, reviews, missing, {}]
      end
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  data = Chain::PaidLimits.prepare(pairs.map { Chain::PaidFormal.gather(*_1) })
  incoming = Chain::IncomingLimits.split(data, pairs.map { Chain::IncomingLimits.reasons(*_1) })
  absent = Chain::AbsentLimits.split(incoming, pairs.map(&:first))
  split = Chain::EntryLimits.split(absent, pairs.map(&:first))
  split = Chain::ViewLimits.split(split, pairs.map(&:first))
  p split.flat_map { _1.last.values }.tally
  trials = Chain::PaidLimits.trials(split)
  trials[:shared_check] = Chain::PaidLimits.measure(Chain::ViewLimits.paid(split), nil)
  Chain::PaidLimits.report(split, trials, pairs.map(&:last))
end
