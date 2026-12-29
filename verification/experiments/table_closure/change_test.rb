# frozen_string_literal: true

require "tmpdir"
require "open3"
require "json"
require_relative "measure"

# A change in the app should identify the broken line in the test before
# executing it. Keep the caller fixed and change only the selected return.
def check(scarp, root, type)
  File.write(File.join(root, "sig/shop.rbs"), "class Shop\n  def label: () -> #{type}\nend\n")
  out, err, status = Open3.capture3(scarp, "check", "--jobs=1", "--format=json", chdir: root)
  raise err unless [0, 1].include?(status.exitstatus)

  files = JSON.parse(out).fetch("files")
  raise unless files.any? { _1["path"] == "test/shop_test.rb" && _1["status"] == "typed" }

  diagnostics = files.flat_map do |file|
    file.fetch("diagnostics").map { [file["path"], _1.dig("start", "line"), _1["code"], _1.dig("call", "method_name")] }
  end
  raise unless diagnostics.empty? == status.success?

  diagnostics
end

Dir.mktmpdir do |root|
  %w[sig test].each { Dir.mkdir(File.join(root, _1)) }
  File.write(File.join(root, "Steepfile"), "target :app do\n  check \"test\"\n  signature \"sig\"\nend\n")
  File.write(File.join(root, "test/shop_test.rb"), "Shop.new.label.upcase\n")
  scarp = ENV.fetch("SCARP", "scarp")
  raise unless check(scarp, root, "untyped").empty?

  { "123.to_s" => "::String", '"book".empty?' => "bool" }.each do |body, expected|
    tr = Protocols.new(hypotheses: [])
    tr.enabled = %w[bool str int]
    program = tr.translate("class Shop\n  def label = #{body}\nend\n")
    plan = IvarChecker.new.build_result_plan(program, hypotheses: [], translator: tr)
    rows, _, cert = solve(plan, false, tr.body_names.values.reduce(Set.new, :|))
    type = rows.fetch(["Shop", "label"])
    raise unless type == expected

    proof = File.join(root, "Row.lean")
    cert.write(proof)
    raise unless system("lean", proof)

    errors = check(scarp, root, type)
    want = type == "bool" ? [["test/shop_test.rb", 1, "Ruby::NoMethod", "upcase"]] : []
    raise errors.inspect unless errors == want

    puts "#{type} caller diagnostics #{errors.size}"
  end
end
