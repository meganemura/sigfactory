# frozen_string_literal: true

# ruby write_cases.rb DIR writes each form as a case file of bin/probe, one
# shop a form, and as the RUN that real.rb of ../unshared_objects asks for.
require_relative "forms"
FORMS.each do |name, form|
  shop = { "config" => "Sigfactory.infer_types = true\n", "write" => form[:write] }
  File.write(File.join(ARGV.fetch(0), "#{name}_shop_cases.rb"), "# frozen_string_literal: true\nRUN = #{"(#{form[:run]})".inspect}.freeze\nSHOP = #{shop.inspect}.freeze\nCASES = [[#{name.inspect}, nil, \"7\", #{form[:target].inspect}]].freeze\n")
end
