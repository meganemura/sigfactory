load File.join(ENV.fetch("FORMS"), "forms.rb")
ONLY = ENV.fetch("ONLY")
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => FORMS.fetch(ONLY).first }.freeze
NAME = ONLY == "pragma" ? "cid" : "kwsize"
CASES = [[ONLY, nil, ONLY.start_with?("right") ? "\"a\"" : ":odd", "Bin##{NAME}"]].freeze
