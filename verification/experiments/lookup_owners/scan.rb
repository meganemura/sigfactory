# frozen_string_literal: true

require_relative "policy"

texts = Dir["lib/**/*.rb"].sort.map { |file| File.read(file) }
puts "#{texts.size} files"
POLICIES.each do |policy|
  program = translator(policy, GAMMA).translate_files(texts)
  reasons = program.havocs.map(&:reason).tally
  p [policy, program.havocs.size, reasons.values_at("core_meta:method", "core_meta:public_method")]
end
