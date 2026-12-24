# frozen_string_literal: true

# Right uses of the typed methods, one a line: of a record, a controller, a view, and a stored file.
# Ruby runs each with no error (but the two the README names), so `sigfactory check` should refuse none.
RECORD = <<~'X'.lines(chomp: true).reject(&:empty?)
  changes["status"]
  changes[:status]&.last
  changes.key?(:status)
  changes.keys.include?("status")
  saved_changes.each { |name, (before, after)| [name, before, after] }
  saved_changes.map { |name, pair| "#{name}: #{pair.last}" }.join(", ")
  saved_changes.transform_values(&:last)
  saved_changes.except("updated_at").any?
  saved_changes.except(:updated_at, :created_at).present?
  saved_changes.slice(:status, :id).keys
  saved_changes.symbolize_keys
  saved_changes.deep_symbolize_keys
  saved_changes.with_indifferent_access[:status]
  saved_changes.to_h { |k, v| [k.to_sym, v] }
  saved_changes.to_json
  saved_changes.dig("status", 0)
  saved_changes.fetch(:status, nil)
  saved_changes.fetch("status") { [nil, nil] }
  saved_changes.select { |k, _| k == "status" }.values.flatten
  saved_changes.reject { |k, _| k == "status" }.empty?
  saved_changes.merge("a" => 1).size
  saved_changes.reverse_merge(a: 1)
  saved_changes.compact_blank.count
  saved_changes.to_a.first
  saved_changes.sort_by { |k, _| k }
  saved_changes.sum { |_, v| v.size }
  saved_changes.find { |k, _| k == "status" }&.first
  saved_changes.filter_map { |k, v| k if v.last }
  saved_changes.each_with_object({}) { |(k, v), all| all[k] = v }
  saved_changes.dup.delete("status")
  saved_changes.deep_dup.tap { |all| all.delete(:status) }
  saved_changes.values_at("status", "id")
  saved_changes.stringify_keys == saved_changes
  saved_changes.presence || "none"
  saved_changes.is_a?(Hash) ? 1 : 2
  saved_changes.inspect + changes.to_s
  (saved_changes || {}).keys
  saved_changes&.keys
  saved_changes.any? { |k, _| k == "status" }
  previous_changes.has_key?(:status) && previous_changes[:status].first
  previous_changes.to_a.each { |name, pair| [name, pair] }
  previous_changes.blank?
  previous_changes.length + 1
  previous_changes.sort.to_h
  previous_changes.group_by { |k, _| k }
  previous_changes.min_by { |k, _| k }
  previous_changes.to_query
  previous_changes.merge!(b: 2)
  previous_changes.freeze.frozen?
  previous_changes.assert_valid_keys(*previous_changes.keys)
  previous_changes.with_defaults(a: 1)
  self.class.count_by_sql("select 2") + 1
  self.class.count_by_sql(["select ?", 2]).to_s
  self.class.count_by_sql("select 2").positive?
  self.class.count_by_sql("select 2") / 2.0
  previous_changes => { **rest }
X
PARAMS = <<~'X'.lines(chomp: true).reject(&:empty?)
  params.key?(:a) && params[:a]
  params.key?("a") ? 1 : 2
  !params.include?(:a)
  params.has_key?(:a) & true
  params.member?(:a) == true
  params.to_s + "a"
  params.to_s.truncate(20)
  params.permit(:a, :b).to_h
  params.permit(:a, :b).to_h[:a]
  params.permit(:a, :b).to_h["a"]
  params.permit(:a, :b).to_h.symbolize_keys
  params.permit(:a, :b).to_h.deep_symbolize_keys.fetch(:a, nil)
  given(**params.permit(:a, :b).to_h.symbolize_keys)
  given(**params.permit(:a, :b).to_h)
  params.permit(:a, :b).to_h.to_options
  params.permit(:a, :b).to_h.merge(c: 1)[:c]
  params.permit(:a, :b).to_h.merge(c: 1).keys
  params.permit(:a, :b).to_h.reverse_merge(c: 1)[:c]
  params.permit(:a, :b).to_h.except(:a).size
  params.permit(:a, :b).to_h.slice(:a).any?
  params.permit(:a, :b).to_h.compact_blank
  params.permit(:a, :b).to_h.transform_values(&:to_s)
  params.permit(:a, :b).to_h.transform_keys(&:to_sym)
  params.permit(:a, :b).to_h.transform_keys { |k| k.to_s.camelize(:lower) }
  params.permit(:a, :b).to_h.select { |_, v| v.present? }
  params.permit(:a, :b).to_h.reject { |_, v| v.blank? }.to_query
  params.permit(:a, :b).to_h.each { |k, v| [k, v] }
  params.permit(:a, :b).to_h.map { |k, v| "#{k}=#{v}" }
  params.permit(:a, :b).to_h.tap { |h| h[:c] = 1 }
  params.permit(:a, :b).to_h.dig(:a)
  params.permit(:a, :b).to_h.fetch(:a) { 1 }
  params.permit(:a, :b).to_h.delete(:a)
  params.permit(:a, :b).to_h.extract!(:a)
  params.permit(:a, :b).to_h.values_at(:a, :b)
  params.permit(:a, :b).to_h.to_json
  params.permit(:a, :b).to_h.to_hash
  params.permit(:a, :b).to_h.to_h
  params.permit(:a, :b).to_h.with_indifferent_access
  params.permit(:a, :b).to_h.key?(:a)
  params.permit(:a, :b).to_h.presence
  params.permit(:a, :b).to_h.sort
  params.permit(:a, :b).to_h.dup.update(a: 1)
  params.permit(:a, :b).to_h == {}
  params.permit(:a, :b).to_h { |k, v| [k, v] }
  params.permit(:a, :b).to_h { |k, v| [k.to_sym, v] }.keys
  { c: 1 }.merge(params.permit(:a, :b).to_h)
  { c: 1, **params.permit(:a, :b).to_h }
  Order.where(params.permit(:status).to_h).to_a
  Order.new(params.permit(:status).to_h)
  Order.new(**params.permit(:status).to_h)
  Order.new.assign_attributes(params.permit(:status).to_h)
  url_for(params.permit(:a).to_h.merge(only_path: true, controller: "parts", action: "index"))
  params.permit(:a).to_h.deep_merge(a: 1)
  params.permit(:a).to_h.with_defaults(a: 1)
  params.permit(:a).to_h.nested_under_indifferent_access
  params.permit(:a).to_h.default
  params.permit(:a).to_h.assoc("a")
  params.permit(:a).to_h.regular_writer("a", 1)
  params.permit(:a).to_h.count
  params.permit(:a).to_h.filter_map { |k, v| k if v }
  params.permit(:a).to_h.sum { |_, v| v.to_i }
  params.permit(:a).to_h.each_with_object({}) { |(k, v), all| all[k] = v }
  params.permit(:a).to_h.inject({}) { |all, (k, v)| all.merge(k => v) }
  params.permit(:a).to_h.partition { |k, _| k == "a" }
  params.permit(:a).to_h.invert
  params.permit(:a).to_h.excluding(:a)
  params.permit(:a).to_h.any? { |k, v| k && v }
  params.permit(:a).to_h.all? { |k, v| k && v }
  params.permit(:a).to_h.find { |k, _| k == "a" }&.last
  params.permit(:a).to_h.group_by { |_, v| v }
  params.permit(:a).to_h.zip([1])
X
VIEW = <<~'X'.lines(chomp: true).reject(&:empty?)
  capture { "a" }&.html_safe
  capture { "a" }.to_s + "b"
  capture { "a" }.presence || "none"
  capture { "a" }.to_s.strip
  safe_join([capture { "a" }, "b"])
  content_tag(:p, capture { "a" })
  tag.p(capture { "a" })
  tag.p { capture { "a" } }
  "#{capture { "a" }}b"
  tag.p("a") + capture { "a" }.to_s
  tag.p("a") << capture { "a" }.to_s
  concat(capture { "a" })
  capture("x", 1) { |a, b| "#{a}#{b}" }
  capture(size: 1) { |size:| size.to_s }
  capture { "a" }.blank? ? "c" : "d"
  sanitize("<b>a</b>").to_s
  sanitize("<b>a</b>", tags: %w[b], attributes: []).to_s.html_safe
  sanitize("<b>a</b>", tags: %w[b]) || "none"
  sanitize(nil).to_s
  sanitize("a", scrubber: nil)
  content_tag(:p, sanitize("a"))
  simple_format(sanitize("a").to_s)
  strip_tags(sanitize("a").to_s)
  raw(sanitize("a"))
  truncate(sanitize("a").to_s, length: 3)
  button_tag("Pay", class: "row") + tag.br
  button_tag(class: "row") { "Pay" }
  button_tag(type: "button", data: { a: 1 }) { tag.b("a") }
  button_tag("Pay", { class: "row" })
  button_tag "Pay", type: :submit, disabled: true
  button_tag(nil, class: "x")
  button_tag.to_s
  button_tag("Pay").html_safe?
  tag.price_list("a", id: 1, data: { a: 1 }) { "b" }
  tag.price_list + tag.price_list
  tag.price_list(class: ["a", { b: true }]).to_s
  tag.price_list("a", "data-id" => 1)
  tag.price_list { safe_join([tag.b("a")]) }
  tag.public_send(:price_list, "a")
  tag.price_list(*["a"], **{ id: 1 })
  ActiveSupport::SecurityUtils.secure_compare("a", params[:a].to_s)
  ActiveSupport::SecurityUtils.secure_compare(ENV["A"].to_s, "b") || "c"
  ActiveSupport::SecurityUtils.secure_compare("a", "b") ? 1 : 2
  ActiveSupport::SecurityUtils.secure_compare(ENV.fetch("PATH"), "b")
  ActiveSupport::SecurityUtils.secure_compare(Digest::SHA256.hexdigest("a"), "b")
  ActiveSupport::SecurityUtils.secure_compare("a".html_safe, "b")
  ActiveSupport::SecurityUtils.secure_compare(ENV["PATH"], "b")
  ActiveSupport::SecurityUtils.fixed_length_secure_compare("a", "b")
  Rails.application.routes.recognize_path("/orders")[:controller]
  Rails.application.routes.recognize_path("/orders").slice(:controller, :action).values
  Rails.application.routes.recognize_path("/orders", method: :get).merge(a: 1)
  Rails.application.routes.recognize_path("/orders", { method: "GET" }) => { controller: }
  Rails.application.routes.recognize_path(orders_path).fetch(:action)
X
BLOBS = <<~'X'.lines(chomp: true).reject(&:empty?)
  blob.filename.to_s.downcase
  blob.filename.base + ".pdf"
  blob.filename.extension
  blob.filename.extension_with_delimiter.delete(".")
  blob.filename.sanitized
  blob.filename.to_s == "a"
  "a" + blob.filename.to_s
  "a#{blob.filename}"
  "a" + blob.filename
  File.join("/tmp", blob.filename.to_s)
  File.extname(blob.filename.to_s)
  File.join("/tmp", blob.filename)
  blob.filename.as_json
  blob.filename.to_json
  blob.filename <=> blob.filename
  [blob.filename, blob.filename].max
  blob.filename == blob.filename
  blob.filename.extension_without_delimiter
  blob.filename.presence
  "a.png".end_with?(blob.filename)
X
