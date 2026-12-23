# frozen_string_literal: true
# Each case of void_family_cases.rb as a shop of its own: a plain project gets no void.
require "fileutils"; load File.expand_path("void_family_cases.rb", __dir__); FileUtils.mkdir_p("s")
CASES.each do |name, text, _, target|
  files = {}
  text.split(/^(?=(?:class|module) )/).each { |part| files["app/models/#{part[/\A\w+ (\w+)/, 1].downcase}.rb"] = part }
  n = name.tr(" ", "_")
  rows = [[name, nil, ":odd", target], ["#{name}, low", nil, ":odd", "Low#run_it"]]
  File.write("s/#{n}_shop_cases.rb", "SHOP = { \"write\" => #{files.inspect} }.freeze\nCASES = #{rows.inspect}.freeze\n")
end
