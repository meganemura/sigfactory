# frozen_string_literal: true

require_relative "return_witnesses"

class ArgumentSupport < ReturnWitnesses
  def selected?(kind, id, edges)
    return false if @omit == id
    return false if @passes && !edges.all? { |edge| edge.kind == :pass }
    super
  end

  def audit(c)
    f = models(:none, wide: true)
    only = models(:parameters, wide: true, forward: false)
    both = models(:parameters, wide: true)
    concrete, opaque = paths
    @passes = true
    passes = models(:parameters, wide: true)
    @passes = false
    gains = @ids.select { |id| f[id].size > 1 && both[id].one? }
    necessary = Hash.new(0)
    @rows.each do |key, edges|
      next unless selected?(:parameters, key, edges)
      c[:rows] += 1
      @omit = key
      trial = models(:parameters, wide: true)
      @omit = nil
      lost = gains.select { |id| trial[id] != both[id] }
      next if lost.empty?
      c[:essential_rows] += 1
      c[[:inputs, edges.map(&:kind).uniq.sort]] += 1
      lost.each { |id| necessary[id] += 1 }
    end
    @ids.each do |id|
      [f, only, both].each_with_index { |t, i| c[[i, [2, t.fetch(id).size].min]] += 1 }
    end
    gains.each do |id|
      c[:gains] += 1
      c[[:needed, necessary[id]]] += 1
      c[:passes] += 1 if passes[id] == both[id]
      c[:joint] += 1 unless only[id].one?
      c[:opaque] += 1 if opaque[id]
      c[:different] += 1 unless (concrete[id] - both[id]).empty?
      c[:unsupported] += 1 if concrete[id].empty?
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| ArgumentSupport.new(Input.read(root)).audit(counts) }
  p counts
end
