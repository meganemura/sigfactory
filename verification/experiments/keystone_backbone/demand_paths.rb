# frozen_string_literal: true

require_relative "site_ranking"

class DemandPaths < SiteRanking
  def demands(mode)
    out = @ids.to_h { |id| [id, @scan.demands.fetch(id, Set.new).dup] }
    return out if mode == :direct
    queue = out.select { |_, names| !names.empty? }.keys
    queue.each do |id|
      edges = @rows.fetch(id, [])
      next if mode == :copy && edges.size != 1
      edges.each do |e|
        next if e.message || !out.key?(e.source)
        dest = out.fetch(e.source)
        next if out[id].subset?(dest)
        dest.merge(out[id])
        queue << e.source
      end
    end
    out
  end

  def audit(c)
    [false, true].each do |wide|
      f = models(:none, wide: wide)
      full = @base | self.class.core.keys
      full += %i[other1 other2] if wide
      allowed = Hash.new do |h, name|
        h[name] = full.select do |label|
          label.is_a?(Symbol) || @methods[label].include?(name) ||
            self.class.core[label]&.include?(name) || self.class.core.fetch("::Object").include?(name)
        end
      end
      %i[direct copy all].each do |mode|
        demands(mode).each do |id, names|
          sets = names.map { |name| allowed[name] }
          extra = sets.reduce(full, :&)
          result = f[id] & extra
          key = [wide, mode]
          [extra, result].each_with_index { |t, i| c[key + [i, [t.size, 2].min]] += 1 }
          next if names.empty? || f[id].one?
          c[key + [:open]] += 1
          if wide && mode == :all && f[id].include?(:other1)
            causes = blockers(id)
            c[key + [:boundary, causes.one? ? causes.first : causes.empty? ? :finite : :multiple]] += 1
          end
          if names.size > 1
            c[key + [:multi]] += 1
            c[key + [:outside]] += 1 if f[id].include?(:other1)
            c[key + [:strict]] += 1 if sets.all? { |s| (s & f[id]).size > result.size }
          end
          next unless result.one?
          c[key + [:gain]] += 1
          c[key + [:joint]] += 1 if sets.all? { |s| (s & f[id]).size > 1 }
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| DemandPaths.new(Input.read(root)).audit(counts) }
  counts.group_by { |k, _| k.take(2) }.each { |key, rows| p [key, rows.to_h.transform_keys { |k| k.drop(2) }] }
end
