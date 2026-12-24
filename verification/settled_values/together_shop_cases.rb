# frozen_string_literal: true

# Several forms of shop_cases.rb or question_cases.rb in one booted shop, each
# with names of its own, for a first look: a rule that turns on one name
# answers each form apart. TOGETHER holds the names of the forms, one a line.
# A form that comes out untyped here may be hidden by another, so run it alone.
names = File.readlines(ENV.fetch("TOGETHER"), chomp: true)
ENV["ONLY"] = names.first
load File.join(__dir__, ENV.fetch("FROM", "shop_cases.rb"))
Object.send(:remove_const, :SHOP)
Object.send(:remove_const, :CASES)
OWN_WORDS = %w[Note Sheet Talk Later Wide Runs Told Card Pause Rest Bag Reader LentHelper Low Taker Loud].freeze
OWN_NAMES = %w[LIMIT WAIT handed lent told said one wait lend].freeze
fill = lambda do |text, at|
  text.gsub(/\b(#{(OWN_WORDS - ["LentHelper"]).join("|")})\b/) { "#{$1}#{at.capitalize}" }.gsub("LentHelper", "Lent#{at.capitalize}Helper")
      .gsub(/\b(#{OWN_NAMES.join("|")})\b(?!=)/) { |word| word == word.upcase ? "#{word}_#{at.upcase}" : "#{word}_#{at}" }
      .gsub("\"han\#{\"ded\"}\"", "\"han\#{\"ded_#{at}\"}\"").gsub("\"ded\"", "\"ded_#{at}\"")
      .gsub("app/models/", "app/models/").gsub("self.on_", "self.one_")
end
path = lambda do |name, at|
  dir, base = File.split(name)
  stem = File.basename(base, ".rb")
  "#{dir}/#{stem == "lent_helper" ? "lent_#{at}_helper" : stem.sub(/(_spec|_test)?\z/) { "_#{at}#{$1}" }}.rb"
end
files = {}
rows = names.each_with_index.map do |name, index|
  at = "q#{("a".ord + index).chr}"
  wrote, value, target = FORMS.fetch(name)
  wrote.each { |file, text| files[file == "Steepfile" ? file : path.(file, at)] = file == "Steepfile" ? text : fill.(text, at) }
  [name, nil, fill.(value, at), fill.(target, at)]
end
SHOP = { "write" => files }.freeze
CASES = rows.freeze
