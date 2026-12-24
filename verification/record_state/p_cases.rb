load File.join(ENV.fetch("FORMS"), "forms.rb")
ONLY = ENV.fetch("ONLY")
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => FORMS.fetch(ONLY).first }.freeze
CASES = [[ONLY, nil, ":odd", FORMS.fetch(ONLY)[1]]].freeze
