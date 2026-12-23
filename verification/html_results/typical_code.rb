# frozen_string_literal: true

# Ordinary view helpers around the calls that give HTML, to ask of a
# checkout: is one that runs refused, and is a misspelled method on such a
# result reported?
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile SIGFACTORY=<checkout> SHOP=<booted shop> \
#     bundle exec ruby typical_code.rb <new folder>
require "bundler"
require "fileutils"
require "json"
require "open3"

RIGHT = {
  plus_nil: "content_tag(:p, text) + (image_tag(\"a.png\") if text.empty?)",
  plus_string: "content_tag(:p, text) + \" \" + link_to(text, \"/\")",
  plus_number: "content_tag(:p, text) + 3.to_s",
  string_plus: "\"<b>\" + content_tag(:p, text)",
  interpolated: "\"\#{content_tag(:p, text)} \#{raw(text)}\".html_safe",
  joined: "safe_join([content_tag(:p, text), text, nil, 3], \", \")",
  joined_map: "safe_join(%w[a b].map { |one| content_tag(:li, one) })",
  joined_relation: "safe_join(Order.all.map { |order| content_tag(:li, order.total.to_s) }, tag(:br))",
  joined_range: "safe_join((1..3).map { |one| content_tag(:li, one) })",
  map_join: "%w[a b].map { |one| content_tag(:li, one) }.join.html_safe",
  sum_buffers: "%w[a b].map { |one| content_tag(:li, one) }.sum(\"\".html_safe)",
  reduce: "%w[a b].map { |one| content_tag(:li, one) }.reduce(:+)",
  reduce_or: "[].map { |one| content_tag(:li, one) }.reduce(:+) || \"\"",
  inject_block: "%w[a b].inject(\"\".html_safe) { |held, one| held + content_tag(:li, one) }",
  inject_shovel: "%w[a b].inject(\"\".html_safe) { |held, one| held << content_tag(:li, one) }",
  each_object: "%w[a b].each_with_object(\"\".html_safe) { |one, held| held << content_tag(:li, one) }",
  shovel_nil: "html = content_tag(:p, text)\nhtml << nil\nhtml << text\nhtml",
  shovel_chain: "content_tag(:p, text) << \" \" << link_to(text, \"/\")",
  buffer_new: "html = ActiveSupport::SafeBuffer.new\nhtml << content_tag(:p, text)\nhtml.safe_concat(\"<br>\")\nhtml",
  buffer_new_text: "html = ActiveSupport::SafeBuffer.new(\"<p>\")\nhtml.concat(text)\nhtml",
  written_again: "html = \"\"\nhtml += content_tag(:p, text)\nhtml += \"x\"\nhtml",
  written_again_buffer: "html = content_tag(:p, text)\nhtml += content_tag(:p, text) if text\nhtml += text\nhtml",
  written_or: "html = nil\nhtml ||= content_tag(:p, text)\nhtml",
  one_or_text: "text.empty? ? text : content_tag(:p, text)",
  one_or_nil: "content_tag(:p, text) if text.empty?",
  strip: "content_tag(:p, text).strip.html_safe",
  gsub: "content_tag(:p, text).gsub(\"a\", \"b\").html_safe",
  gsub_block: "content_tag(:p, text).gsub(/a/) { |one| one.upcase }.html_safe",
  sub_index: "content_tag(:p, text)[0, 3].to_s",
  slice: "content_tag(:p, text).slice(0, 3).to_s",
  size: "content_tag(:p, text).size + content_tag(:p, text).length",
  squish: "content_tag(:p, text).squish",
  truncate: "truncate(content_tag(:p, text), length: 5, escape: false)",
  truncated: "content_tag(:p, text).truncate(5)",
  presence: "content_tag(:p, text).presence",
  blank: "content_tag(:p, text).blank? ? nil : 3",
  start_with: "content_tag(:p, text).start_with?(\"<p\")",
  match: "content_tag(:p, text) =~ /<p>/",
  match_method: "content_tag(:p, text).match(/<p>/).to_s",
  to_str: "content_tag(:p, text).to_str",
  to_s_twice: "content_tag(:p, text).to_s.to_s.html_safe",
  html_safe_twice: "content_tag(:p, text).html_safe.html_safe?",
  dup: "content_tag(:p, text).dup.concat(\"x\")",
  freeze_it: "content_tag(:p, text).freeze.html_safe?",
  times: "tag(:br) * 3",
  percent: "content_tag(:p, \"%s\") % text",
  format: "format(content_tag(:p, \"%s\"), text)",
  lines: "content_tag(:p, text).lines.map(&:strip).join",
  split: "content_tag(:p, text).split(\">\").first.to_s",
  equal: "content_tag(:p, text) == \"<p>\" || content_tag(:p, text).eql?(text)",
  as_json: "{ html: content_tag(:p, text) }.to_json",
  encoded: "content_tag(:p, text).encode(\"UTF-8\").b.size",
  insert: "html = content_tag(:p, text)\nhtml.insert(0, \"<hr>\")\nhtml.prepend(\"x\")\nhtml",
  replaced: "html = content_tag(:p, text)\nhtml.replace(\"x\")\nhtml",
  chars: "content_tag(:p, text).each_char.first.to_s",
  symbol: "content_tag(:p, text).to_sym.to_s",
  # The arguments.
  tag_block: "content_tag(:div, class: \"a\") { content_tag(:p, text) + text }",
  tag_block_do: "content_tag(:div) do\n  concat content_tag(:p, text)\n  concat text\nend",
  tag_block_output: "content_tag(:ul) { safe_join(%w[a b].map { |one| content_tag(:li, one) }) }",
  tag_data: "content_tag(:p, text, data: { id: 3, on: true }, class: [\"a\", nil, { b: true }])",
  tag_nil: "content_tag(:p, nil)",
  tag_number: "content_tag(:p, 3)",
  tag_options_nil: "content_tag(:p, text, nil)",
  tag_unescaped: "content_tag(:p, text, {}, false)",
  tag_name_text: "content_tag(\"p\", text)",
  tag_old: "tag(\"br\", { clear: \"left\" }, true) + tag(:hr)",
  tag_input: "tag(:input, type: \"text\", disabled: true)",
  link_block: "link_to(\"/\", class: \"a\") { content_tag(:p, text) }",
  link_block_only: "link_to(\"/\") { text }",
  link_nil: "link_to(nil, \"/\")",
  link_record: "link_to(\"order\", Order.first)",
  link_list: "link_to(\"order\", [Order.first])",
  link_symbol: "link_to(\"back\", :back)",
  link_hash: "link_to(\"orders\", { controller: \"orders\", action: \"show\", id: 3 }, class: \"a\")",
  link_image: "link_to(image_tag(\"a.png\", alt: text), \"/\")",
  link_one: "link_to(\"/orders\")",
  button: "button_to(\"x\", \"/\", method: :delete, form: { data: { turbo: false } })",
  button_block: "button_to(\"/\") { text }",
  image: "image_tag(\"a.png\", size: \"3x3\", data: { a: 1 })",
  image_class: "image_tag(\"a.png\", class: [\"a\", (\"b\" if text)])",
  raw_number: "raw(3) + raw(:a) + raw(nil)",
  raw_text: "raw(\"<b>\").html_safe?",
  form: "form_with(url: \"/\") { |form| form.text_field(:name) }",
  form_model: "form_with(model: Order.first, url: \"/\") { |form| form.label(:total) + form.number_field(:total) }",
  form_none: "form_with(url: \"/\")",
  form_block_concat: "form_with(url: \"/\") do |form|\n  concat form.text_field(:name)\n  concat form.submit\nend",
  safe_text: "text.html_safe + text",
  safe_literal: "\"<br>\".html_safe",
  safe_nav: "(text if text)&.html_safe",
  safe_h: "h(text) + h(content_tag(:p, text))",
  capture: "capture { content_tag(:p, text) }.to_s",
  handed_text: "text_of(content_tag(:p, text))",
  handed_list: "[content_tag(:p, text), text].map { |one| one.upcase }.join",
  kept_hash: "kept = { a: content_tag(:p, text) }\nkept[:b] = text\nkept.values.join",
  kept_list: "kept = []\nkept << content_tag(:p, text)\nkept << text\nkept.join",
  kept_list_typed: "kept = [content_tag(:p, text)]\nkept << text\nkept << nil\nsafe_join(kept)",
  kept_ivar: "@html = content_tag(:p, text)\n@html = text\n@html.size",
  kept_default: "with_default(3)",
  case_text: "case content_tag(:p, text)\nwhen String then 1\nelse 2\nend",
  case_buffer: "html = text.empty? ? text : raw(\"<b>\")\ncase html\nwhen ActiveSupport::SafeBuffer then html.html_safe?\nelse html.size\nend"
}.freeze

WRONG = {
  misspelled: "content_tag(:p, text).html_saef",
  misspelled_link: "link_to(text, \"/\").spilt(\">\")",
  misspelled_after_plus: "(content_tag(:p, text) + text).upcaes",
  array_method: "content_tag(:p, text).map { |one| one }",
  misspelled_result: "wrapped(text).trunctae(3)",
  misspelled_safe: "text.to_s.html_safe.sise",
  misspelled_raw: "raw(\"<b>\").html_saef?",
  misspelled_image: "image_tag(\"a.png\").hieght"
}.freeze

root = File.expand_path(ARGV.fetch(0))
abort "#{root} exists" if File.exist?(root)
FileUtils.cp_r(ENV.fetch("SHOP"), root)
FileUtils.rm_rf("#{root}/sig/sigfactory")
Dir["#{root}/app/helpers/*typical*"].each { FileUtils.rm(_1) }
File.write("#{root}/config/sigfactory.rb", "#{File.read("#{root}/config/sigfactory.rb")}\nSigfactory.infer_types = #{ENV["INFER"] != "0"}\n")
place = {}
code = +"module TypicalHelper\n  def text = \"paid order\"\n  def text_of(one) = one.upcase\n  def wrapped(one) = content_tag(:b, one)\n  def with_default(one, html = content_tag(:p, \"a\")) = html.to_s * one\n"
{ right: RIGHT, wrong: WRONG }.each do |kind, bodies|
  bodies.each do |name, body|
    from = code.lines.size + 1
    code << "  def #{kind}_#{name}\n    text = \"paid order\".dup\n#{body}\n  end\n"
    (from..code.lines.size).each { place[_1] = "#{kind}_#{name}" }
  end
end
File.write("#{root}/app/helpers/typical_helper.rb", "#{code}end\n")
File.write("#{root}/run_typical.rb", <<~RUBY)
  customer = Customer.first || Customer.create!(name: "a")
  Order.first || Order.create!(customer: customer, total: 3)
  controller = CardsController.new
  controller.request = ActionDispatch::TestRequest.create
  controller.response = ActionDispatch::TestResponse.new
  ran = TypicalHelper.instance_methods(false).grep(/\\A(right|wrong)_/).to_h do |name|
    view = controller.view_context
    view.extend(TypicalHelper)
    view.public_send(name)
    [name, "runs"]
  rescue Exception => e
    [name, "\#{e.class}: \#{e.message.lines.first.to_s.strip[0, 90]}"]
  end
  File.write("ran.json", JSON.dump(ran))
RUBY
checkout = ENV.fetch("SIGFACTORY")
runs = Thread.new do
  log, = Bundler.with_unbundled_env { Open3.capture2e({ "RAILS_ENV" => "test" }, "bin/rails runner run_typical.rb", chdir: root) }
  File.exist?("#{root}/ran.json") ? JSON.parse(File.read("#{root}/ran.json")) : abort(log)
end
out, err, = Open3.capture3("ruby", "-I#{checkout}/lib", "#{checkout}/exe/sigfactory", "check", "--no-baseline", chdir: root)
lines = out.scan(%r{^(\S+):(\d+):\d+: \[\w+\] (.*)$})
abort "#{out.lines.last(5).join}#{err.lines.last(20).join}" if lines.empty? && !out.include?("diagnostics")
said = lines.group_by { |path, line, _| path == "app/helpers/typical_helper.rb" ? place[line.to_i] : path }.transform_values { |rows| rows.map(&:last) }
ran = runs.value
counts = Hash.new(0)
place.values.uniq.each do |name|
  found = said.delete(name)
  right = name.start_with?("right_")
  word = right ? (found ? "FALSE" : "quiet") : (found ? "said" : "SILENT")
  counts[word] += 1
  note = (ran.fetch(name) == "runs") == right ? "" : " [#{ran.fetch(name)}]"
  puts "#{word.ljust(7)} #{name}#{note} #{found&.first.to_s[0, 160]}"
end
said.each { |path, words| puts "elsewhere #{path} #{words.first(2)}" }
puts counts.map { |word, count| "#{word} #{count}" }.join(", ")
