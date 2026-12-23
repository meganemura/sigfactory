# frozen_string_literal: true

# The initializes of strings_shop_b_cases.rb that stay typed on the head.
text = File.read(File.join(__dir__, "strings_shop_b_cases.rb")) 
holder = Module.new
holder.module_eval(text)
wanted = %w[Fb01 Fb30 Fb31]
SHOP = { "write" => holder::FORMS.slice(*wanted).to_h { |name, code| ["app/models/#{name.downcase}.rb", code] } }.freeze
CASES = holder::CASES.select { wanted.include?(_1[0]) }.freeze
