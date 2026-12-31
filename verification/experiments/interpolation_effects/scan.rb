# frozen_string_literal: true

require_relative "parts"

files = Dir["lib/**/*.rb"].sort
[[], %w[H_lib_ivar_frame H_lib_block_self H_rails_generated]].each do |gamma|
  counts = Hash.new(0)
  delta = Hash.new(0)
  files.each do |file|
    source = File.read(file)
    stock, trial = [Sigfactory::Semantics::Translator, WithParts].map do |klass|
      klass.new(hypotheses: gamma).translate(source).havocs
    end
    counts[:stock] += stock.size
    counts[:trial] += trial.size
    counts[:more] += 1 if trial.size > stock.size
    counts[:less] += 1 if trial.size < stock.size
    stock.each { |h| delta[h.reason] -= 1 }
    trial.each { |h| delta[h.reason] += 1 }
  end
  p [files.size, gamma, counts]
  p delta.reject { |_, n| n.zero? }.sort_by { |reason, n| [-n, reason] }.first(5)
end
