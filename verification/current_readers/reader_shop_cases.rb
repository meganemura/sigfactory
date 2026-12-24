load File.join(ENV.fetch("FORMS"), "forms.rb")
ONLY = ENV.fetch("ONLY")
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => FORMS.fetch(ONLY) }.freeze
CASES = [[ONLY, nil, ONLY.start_with?("right") ? "1" : ":odd", "Desk#badge"]].freeze
