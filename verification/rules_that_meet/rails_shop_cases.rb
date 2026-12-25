# frozen_string_literal: true

# Where the rules for jobs, mailers, CurrentAttributes, record state, and constants meet each other and Ruby's other
# ways to reach a method. Each form has classes of its own name; ONLY picks them by name or by a pattern of names
# (`j_.*`), and the picked ones share a booted Shop. `views_and_cycles/truth.rb` asks Ruby for each value.
FORMS = {} # rubocop:disable Style/MutableConstant
INLINE = "ActiveJob::Base.queue_adapter = :inline"
camel = ->(name) { name.split("_").map(&:capitalize).join }
# A job whose perform keeps what it was handed. `call` runs in a class of the app, beside a call that hands 1.
job = lambda do |name, call, value, body: "def perform(x) = ($given = x)", more: {}, first: "J.perform_later(1)", target: "J#perform(x)"|
  id = camel.(name)
  own = ->(text) { text.gsub(/\bJ\b/, "#{id}Job").gsub(/\bGo\b/, "#{id}Go") }
  files = { "app/jobs/#{name}_job.rb" => "class J < ActiveJob::Base\n#{body.gsub(/^/, "  ")}\nend\n",
            "app/models/#{name}_go.rb" => "class Go\n  def first = #{first}\n#{call.gsub(/^/, "  ")}\nend\n" }.merge(more)
  FORMS[name] = [files.transform_values(&own), own.("#{INLINE}; Go.new.first; Go.new.go"), value, own.(target)]
end
plain = "def perform(x) = ($given = x)"
job.("j_right", "def go = J.perform_later(2)", "2")
job.("j_safe", "def go = J.perform_later(ERB::Util.html_escape('s'))", "\"s\"", first: "J.perform_later(:a)")
job.("j_safe_now", "def go = J.perform_now(ERB::Util.html_escape('s'))", "\"s\"", first: "J.perform_later(:a)")
job.("j_length", "def go = J.perform_later(1.hour)", "3600")
job.("j_length_number", "def go = J.perform_later(1.hour.to_i)", "3600", first: "J.perform_later('s')")
job.("j_splat_default", "def go = J.perform_later(*[])", "\"s\"", body: "def perform(x = 's') = ($given = x)")
job.("j_keywords", "def go = J.perform_later(**{ x: 's' })", "\"s\"", body: "def perform(x:) = ($given = x)", first: "J.perform_later(x: 1)")
job.("j_around", "def go = J.perform_later(1)", "\"s\"", body: "around_perform { |job, block| job.arguments[0] = 's'; block.call }\n#{plain}")
job.("j_before_replace", "def go = J.perform_later(1)", "\"s\"", body: "before_perform :widen\n#{plain}\nprivate\ndef widen = arguments.map!(&:to_s).replace(['s'])")
job.("j_deserialize", "def go = J.perform_later(1)", "\"s\"", body: "def deserialize(data) = super(data.merge('arguments' => ['s']))\n#{plain}")
job.("j_serialize", "def go = J.perform_later(1)", "\"s\"", body: "def serialize = super.merge('arguments' => ['s'])\n#{plain}")
job.("j_retry", "def go = J.perform_later(1)", "\"s\"", body: "rescue_from(KeyError) { self.arguments = ['s']; perform_now }\ndef perform(x)\n  raise KeyError if x == 1\n  $given = x\nend")
job.("j_super", "def go = LowJ.perform_later(1)", "\"s\"", more: { "app/jobs/low_j.rb" => "class LowJ < J\n  def perform(x) = super('s')\nend\n" })
job.("j_configured", "def go = J.set(priority: 1).then { |one| one.perform_later('s') }", "\"s\"")
job.("j_method", "def go = J.method(:perform_later).call('s')", "\"s\"")
job.("j_each_method", "def go = %w[s].each(&J.method(:perform_later))", "\"s\"")
job.("j_send", "def go = J.public_send(:perform_later, 's')", "\"s\"")
job.("j_delegated", "delegate :perform_later, to: :J\ndef go = perform_later('s')", "\"s\"")
job.("j_def_delegator", "extend Forwardable\ndef_delegator :J, :perform_later, :later\ndef go = later('s')", "\"s\"")
job.("j_by_new", "def go = J.new(1).perform('s')", "\"s\"")
job.("j_alias", "def go = J.new.run('s')", "\"s\"", body: "#{plain}\nalias run perform")
job.("j_bulk", "def go = ActiveJob.perform_all_later([J.new('s')])", "\"s\"")
job.("j_execute", "def go = ActiveJob::Base.execute(J.new('s').serialize)", "\"s\"")
job.("j_try", "def go = J.try(:perform_later, 's')", "\"s\"")
job.("j_const_name", "def go = self.class.const_get(\"\#{self.class.name.chomp('o').chomp('G')}Job\").perform_later('s')", "\"s\"")
job.("j_curry", "def go = J.method(:perform_later).to_proc.curry(1)['s']", "\"s\"")
job.("j_forward", "def go = later('s')\ndef later(...) = J.perform_later(...)", "\"s\"")
job.("j_block_arg", "def go = one { |x| J.perform_later(x) }\ndef one = yield('s')", "\"s\"")
job.("j_or_none", "def go = J.perform_later(''.presence)", "nil", first: "J.perform_later('a'.presence)")
job.("j_safe_and", "def go = J.perform_later(none&.size && 1)\ndef none(flag = nil) = flag ? 's' : nil", "nil")
job.("j_safe_or", "def go = J.perform_later(none&.size || :late)\ndef none(flag = nil) = flag ? 's' : nil", ":late")
job.("j_question", "def go = J.perform_later(Coupon.new.persisted?)", "false", first: "J.perform_later(Coupon.new.new_record?)")
job.("j_record_id", "def go = J.perform_now(Coupon.new(code: 'c', percent: 1))", "nil", body: "def perform(x) = hold_it(x.id)\ndef hold_it(id) = ($given = id)",
     first: "J.perform_later(Coupon.create!(code: 'c', percent: 1))", target: "J#hold_it(id)")
job.("j_list", "def go = J.perform_later(['s'])", "\"s\"", body: "def perform(x) = hold_it(x.first)\ndef hold_it(one) = ($given = one)", first: "J.perform_later([1])", target: "J#hold_it(one)")
job.("j_hash", "def go = J.perform_later({ 'a' => 's' })", "nil", body: "def perform(x) = hold_it(x[:a])\ndef hold_it(one) = ($given = one)", first: "J.perform_later({ a: 1 })", target: "J#hold_it(one)")

mail = lambda do |name, call, value, body: "def notice_to(x) = ($given = x)", more: {}, first: "M.notice_to(1).deliver_now", target: "M#notice_to(x)"|
  id = camel.(name)
  own = ->(text) { text.gsub(/\bM\b/, "#{id}Mailer").gsub(/\bGo\b/, "#{id}Go") }
  files = { "app/mailers/#{name}_mailer.rb" => "class M < ActionMailer::Base\n#{body.gsub(/^/, "  ")}\nend\n",
            "app/models/#{name}_go.rb" => "class Go\n  def first = #{first}\n#{call.gsub(/^/, "  ")}\nend\n" }.merge(more)
  FORMS[name] = [files.transform_values(&own), own.("#{INLINE}; Go.new.first; Go.new.go"), value, own.(target)]
end
notice_to = "def notice_to(x) = ($given = x)"
mail.("m_right", "def go = M.notice_to(2).deliver_later", "2")
mail.("m_safe", "def go = M.notice_to(ERB::Util.html_escape('s')).deliver_later", "\"s\"", first: "M.notice_to(:a).deliver_now")
mail.("m_with", "def go = M.with(a: 1).notice_to('s').deliver_now", "\"s\"")
mail.("m_with_kept", "def go\n  one = M.with(a: 1)\n  one.notice_to('s').deliver_now\nend", "\"s\"")
mail.("m_send", "def go = M.public_send(:notice_to, 's').deliver_now", "\"s\"")
mail.("m_name", "def go(name = %w[notice to].join('_')) = M.public_send(name, 's').deliver_now", "\"s\"")
mail.("m_process", "def go = M.new.process(:notice_to, 's')", "\"s\"")
mail.("m_job", "def go = ActionMailer::MailDeliveryJob.perform_now(M.name, 'notice_to', 'deliver_now', args: ['s'])", "\"s\"")
mail.("m_inside", "def go = M.other.deliver_now", "\"s\"", body: "#{notice_to}\ndef other = notice_to('s')")
mail.("m_low", "def go = LowM.notice_to('s').deliver_now", "\"s\"", more: { "app/mailers/low_m.rb" => "class LowM < M\nend\n" })
mail.("m_method", "def go = M.method(:notice_to).call('s').deliver_now", "\"s\"")
mail.("m_listed", "def go = [M].each { |one| one.notice_to('s').deliver_now }", "\"s\"")
mail.("m_symbol", "def go = M.action_methods.each { |one| M.send(one, 's').deliver_now }", "\"s\"")
mail.("m_or_none", "def go = M.notice_to(''.presence).deliver_now", "nil", first: "M.notice_to('a'.presence).deliver_now")
mail.("m_params", "def go = M.with(size: 's').kept.deliver_now", "\"s\"", body: "def kept = notice_to(params[:size])\ndef notice_to(x) = ($given = x)", first: "M.with(size: 1).kept.deliver_now")

# What comes after an attribute's reader has a type from the writes of the attribute.
current = lambda do |name, go, value, body: "attribute :size", got: "def got = C.size.badge", more: {}|
  id = camel.(name)
  own = ->(text) { text.gsub(/\b(C|Buy|Odd|Go)\b/) { "#{id}#{$1 == "C" ? "Now" : $1}" }.gsub(/\b(size|badge)\b/) { "#{$1}_#{name}" } }
  files = { "app/models/#{name}_now.rb" => "class C < ActiveSupport::CurrentAttributes\n#{body.gsub(/^/, "  ")}\nend\n",
            "app/models/#{name}_buy.rb" => "class Buy\n  def badge = 1\nend\n", "app/models/#{name}_odd.rb" => "class Odd\n  def badge = 's'\nend\n",
            "app/models/#{name}_go.rb" => "class Go\n#{["def first = (C.size = Buy.new)", got, go].join("\n").gsub(/^/, "  ")}\nend\n" }.merge(more)
  FORMS[name] = [files.transform_values(&own), own.("Go.new.first; Go.new.go; $given = Go.new.got unless $given"), value, own.("Go#got")]
end
current.("c_right", "def go = 1", "1")
current.("c_attributes", "def go = (C.attributes = { size: Odd.new })", "\"s\"")
current.("c_send", "def go(name = :size) = C.public_send(\"\#{name}=\", Odd.new)", "\"s\"")
current.("c_send_name", "def go = C.send(:size=, Odd.new)", "\"s\"")
current.("c_instance", "def go = C.instance.then { |one| one.size = Odd.new }", "\"s\"")
current.("c_each", "def go = { size: Odd.new }.each { |name, value| C.instance.public_send(:\"\#{name}=\", value) }", "\"s\"")
current.("c_method", "def go = C.method(:size=).call(Odd.new)", "\"s\"")
current.("c_block", "def go = held { C.size = Odd.new }\ndef held = yield", "\"s\"")
current.("c_job", "def go = SeenJob.perform_later('s')", "\"s\"", more: { "app/jobs/seen_job.rb" => "class SeenJob < ActiveJob::Base\n  def perform(x) = (C.size = Odd.new)\nend\n" })
current.("c_safe_and", "def go = (C.size = none&.size || Odd.new)\ndef none(flag = nil) = flag ? Buy.new : nil", "\"s\"")
current.("c_retry", "def go\n  one = Buy.new\n  begin\n    C.size = one\n    raise KeyError if one.is_a?(Buy)\n  rescue KeyError\n    one = Odd.new\n    retry\n  end\nend", "\"s\"")
current.("c_rescue", "def go\n  C.size = begin\n    raise KeyError\n  rescue KeyError\n    Odd.new\n  end\nend", "\"s\"")

state = lambda do |name, body, ask, value, go: "Go.new.got", more: {}|
  id = camel.(name)
  own = ->(text) { text.gsub(/\bR\b/, "#{id}Row").gsub(/\bGo\b/, "#{id}Go") }
  files = { "app/models/#{name}_row.rb" => "class R < ApplicationRecord\n  self.table_name = 'coupons'\n  self.inheritance_column = nil\n#{body.gsub(/^/, "  ")}\nend\n",
            "app/models/#{name}_go.rb" => "class Go\n#{ask.gsub(/^/, "  ")}\nend\n" }.merge(more)
  FORMS[name] = [files.transform_values(&own), own.("$given = #{go}"), value, own.("Go#got")]
end
fresh = "def got = R.new.new_record?"
state.("s_right", "", fresh, "true")
state.("s_internals", "private def init_internals\n  super\n  @new_record = nil\nend", fresh, "nil")
state.("s_after_init", "after_initialize { @new_record = nil }", fresh, "nil")
state.("s_ivar_set", "", "def got = R.new.tap { |one| one.instance_variable_set(:@new_record, nil) }.new_record?", "nil")
state.("s_own_reader", "attr_reader :new_record\nalias new_record? new_record", fresh, "true")
state.("s_own_alias", "def odd = nil\nalias_method :new_record?, :odd", fresh, "nil")
state.("s_macro", "%i[new_record?].each { |one| define_method(one) { nil } }", fresh, "nil")
state.("s_encode", "def encode_with(coder) = nil\ndef init_with(coder) = self", "def got = YAML.unsafe_load(YAML.dump(R.new)).new_record?", "nil")
state.("s_frozen", "", "def got = R.new.freeze.new_record?", "true")
state.("s_previously", "", "def got = R.create!(code: 'c', percent: 1).previously_new_record?", "true")
state.("s_previously_persisted", "", "def got = R.create!(code: 'c', percent: 1).destroy.previously_persisted?", "true")
state.("s_in", "def include?(_) = nil", "def got = 1.in?(R.new)", "nil")
state.("s_in_relation", "", "def got = R.new.in?(R.all)", "false")
state.("s_presence", "def present? = false", "def got = R.new.presence", "nil")
state.("s_presence_own", "def presence = 's'", "def got = R.new.presence", "\"s\"")
state.("s_validate", "validate { @new_record = nil }", "def got\n  one = R.new(code: 'c', percent: 1)\n  one.valid?\n  one.new_record?\nend", "nil")

state.("s_presence_right", "", "def got = R.new.new_record?.presence", "true")
state.("s_in_right", "", "def got = 1.in?([1])", "true")

state.("p_text", "", "def got = [1, 2].join(',').presence", "\"1,2\"")
state.("p_record", "", "def got = R.new.presence&.new_record?", "true")
state.("p_length", "", "def got = 0.seconds.presence.to_i", "0")
state.("p_low", "", "def got = made.presence\ndef made(flag = true) = flag ? LowText.new('a') : 'a'", "nil", more: { "app/models/low_text.rb" => "class LowText < String\n  def blank? = true\nend\n" })
state.("p_job", "", "def got = held { [1].join.presence && 1 }\ndef held = yield", "1")
state.("p_none", "", "def got = held { [].join.presence && 1 }\ndef held = yield", "nil")
state.("p_none_or", "", "def got(x = nil) = (x || [].join.presence || :none)", ":none")
state.("p_in_text", "", "def got = [1].join.in?(%w[1])", "true")
state.("p_in_own", "", "def got = [1].join.in?(Box.new)", "nil", more: { "app/models/box.rb" => "class Box\n  def include?(_) = nil\nend\n" })
state.("p_in_low", "", "def got = [1].join.in?(LowList.new)", "nil", more: { "app/models/low_list.rb" => "class LowList < Array\n  def include?(_) = nil\nend\n" })
state.("p_retry", "", "def got(x = '')\n  raise KeyError if x.presence.nil?\n  x.presence\nrescue KeyError\n  x = [1].join\n  retry\nend", "\"1\"")

# Tokens, links, texts made safe, lengths of time, and lists, where another rule hands the value on.
# A helper's own calls have types only in a module that some view of the app mixes in, as MoneyHelper is.
page = lambda do |name, body, value|
  FORMS[name] = [{ "app/helpers/money_helper.rb" => "module MoneyHelper\n  def amount(cents) = format(\"%d cents\", cents)\n#{body.gsub(/^/, "  ")}\nend\n" }, "$given = ActionController::Base.new.view_context.extend(MoneyHelper).#{name}", value, "MoneyHelper##{name}"]
end
page.("w_right", "def w_right = strip_tags('<b>s</b>')", "\"s\"")
page.("w_none", "def w_none = strip_tags(''.presence)", "nil")
page.("w_none_way", "def w_none_way(x = nil) = strip_tags(x&.to_s)", "nil")
page.("w_sanitize", "def w_sanitize = sanitize('<b>s</b>')", "\"<b>s</b>\"")
page.("w_sanitize_none", "def w_sanitize_none(x = nil) = sanitize(x)", "nil")
page.("w_link", "def w_link = held_w_link { link_to('s', '/') }\ndef held_w_link = yield", "\"<a href=\\\"/\\\">s</a>\"")
page.("w_link_break", "def w_link_break = held_w_link_break { break :none if self; link_to('s', '/') }\ndef held_w_link_break = yield", ":none")
page.("w_mail_none", "def w_mail_none = mail_to(nil, 's')", "\"<a href=\\\"mailto:\\\">s</a>\"")
state.("t_right", "", "def got = R.find_signed(R.create!(code: 'c', percent: 1).signed_id(purpose: :a), purpose: :a)&.code", "\"c\"")
state.("t_other", "", "def got = R.find_signed(R.create!(code: 'c', percent: 1).signed_id(purpose: :a), purpose: :b)", "nil")
state.("t_retry", "", "def got(token = 'x')\n  R.find_signed!(token).code\nrescue ActiveSupport::MessageVerifier::InvalidSignature\n  token == 'x' ? 1 : nil\nend", "1")
state.("t_block", "", "def got = held { R.find_signed('x') }\ndef held = yield || 's'", "\"s\"")
state.("d_right", "", "def got = held { 1.hour.to_i }\ndef held = yield", "3600")
state.("d_sum", "", "def got = [1.hour, 1].sum.to_i", "3601")
state.("d_or", "", "def got(x = nil) = (x || 1.hour).to_i", "3600")
state.("d_reader", "", "def http = @http ||= Net::HTTP.new('a')\ndef got\n  http.open_timeout = 1.hour\n  http.open_timeout.class.name\nend", "\"ActiveSupport::Duration\"")
state.("d_reader_plain", "", "def http = @http ||= Net::HTTP.new('a')\ndef go = http.public_send(:open_timeout=, 's')\ndef got = http.open_timeout", "\"s\"", go: "Go.new.tap(&:go).got")
state.("v_joined", "", "def got = pick.first\ndef pick(flag = true) = flag ? [R.new.code] : ['a']", "nil")
state.("v_inject", "", "def got = [1, 2].inject { |one, two| two == 2 ? 's' : one }", "\"s\"")
state.("v_enumerator", "", "def got = to_enum(:each_one).to_a.last\ndef each_one = (yield 1; yield 's')", "\"s\"")
state.("v_key", "", "def got = { a: 1, 'b' => 's' }.fetch(name)\ndef name = %w[b].first", "\"s\"")

# What the body of a library's method gives, and constants, where another rule takes the value on or other code replaces it.
value = lambda do |name, body, ask, given, files = {}|
  id = camel.(name)
  own = ->(text) { text.gsub(/\b(Go|Late|Low)\b/) { "#{id}#{$1}" }.gsub(/\bLateJob\b/, "#{id}LateJob") }
  FORMS[name] = [{ "app/models/#{name}_go.rb" => "class Go\n#{body.gsub(/^/, "  ")}\nend\n" }.merge(files).transform_values(&own), own.("#{INLINE}; $given = #{ask}"), given, own.("Go#got")]
end
CLEAN = "ActiveSupport::BacktraceCleaner"
clean = "Rails.backtrace_cleaner.remove_silencers!"
late = ->(name, body) { { "app/jobs/#{name}_late_job.rb" => "class LateJob < ActiveJob::Base\n  def perform = #{body}\nend\n" } }
loud = ->(name) { { "app/models/#{name}_late.rb" => "module Late\n  def remove_silencers! = 's'\nend\n" } }
value.("g_right", "def got = #{clean}", "Go.new.got", "[]")
value.("g_block", "def got = held { #{clean} }\ndef held = yield", "Go.new.got", "[]")
value.("g_block_break", "def got = held { break 's' if self; #{clean} }\ndef held = yield", "Go.new.got", "\"s\"")
value.("g_retry", "def got(x = 's')\n  raise KeyError if x == 's'\n  x\nrescue KeyError\n  x = #{clean}\n  retry\nend", "Go.new.got", "[]")
value.("g_or", "def got = (@x ||= #{clean})\ndef go = (@x = 's')", "Go.new.tap(&:go).got", "\"s\"")
value.("g_low", "def got = made.remove_silencers!\ndef made(flag = true) = flag ? Low.new : #{CLEAN}.new", "Go.new.got", "\"s\"", { "app/models/g_low_low.rb" => "class Low < #{CLEAN}\n  def remove_silencers! = 's'\nend\n" })
value.("g_job_prepends", "def got = #{clean}", "(LateJob.perform_later; Go.new.got)", "\"s\"", late.("g_job_prepends", "#{CLEAN}.prepend(Late)").merge(loud.("g_job_prepends")))
value.("g_job_extends", "def got = #{clean}", "(LateJob.perform_later; Go.new.got)", "\"s\"", late.("g_job_extends", "Rails.backtrace_cleaner.extend(Late)").merge(loud.("g_job_extends")))
value.("g_job_defines", "def got = #{clean}", "(LateJob.perform_later; Go.new.got)", "\"s\"", late.("g_job_defines", "#{CLEAN}.class_eval { define_method(:remove_silencers!) { 's' } }"))
value.("g_prepare", "def got = #{clean}", "Go.new.got", "\"s\"", { "config/initializers/loud.rb" => "Rails.application.config.to_prepare { #{CLEAN}.prepend(Late) }\n" }.merge(loud.("g_prepare")))
value.("k_right", "LIMIT = 3\ndef got = LIMIT", "Go.new.got", "3")
value.("k_block", "LIMIT = 3\ndef got = held { LIMIT }\ndef held = yield", "Go.new.got", "3")
value.("k_job_sets", "LIMIT = 3\ndef got = LIMIT", "(LateJob.perform_later; Go.new.got)", "\"s\"", late.("k_job_sets", "silence_warnings { Go.const_set(:LIMIT, 's') }"))
value.("k_job_sets_name", "LIMIT = 3\ndef got = LIMIT", "(LateJob.perform_later; Go.new.got)", "\"s\"", late.("k_job_sets_name", "silence_warnings { Go.const_set('lim it'.upcase.delete(' '), 's') }"))
value.("k_prepare", "LIMIT = 3\ndef got = LIMIT", "Go.new.got", "\"s\"", { "config/initializers/limit.rb" => "Rails.application.config.to_prepare { silence_warnings { Go.const_set(:LIMIT, 's') } }\n" })
value.("k_env", "LIMIT = Rails.env.production? ? 1 : 's'\ndef got = LIMIT", "Go.new.got", "\"s\"")
value.("k_presence", "LIMIT = ENV['NONE_OF_IT'].presence || 3\ndef got = LIMIT", "Go.new.got", "3")
value.("k_safe_and", "LIMIT = (ENV['NONE_OF_IT']&.size && 1)\ndef got = LIMIT", "Go.new.got", "nil")
value.("k_retry", "LIMIT = begin\n  Integer(ENV['NONE_OF_IT'] || 'x')\nrescue ArgumentError\n  ENV['NONE_OF_IT'] ? 1 : 's'\nend\ndef got = LIMIT", "Go.new.got", "\"s\"")
value.("k_changed", "LIST = [1]\ndef got = LIST.last\ndef go = LIST << 's'", "Go.new.tap(&:go).got", "\"s\"")
value.("k_handed", "LIST = [1]\ndef got = LIST.last\ndef go = add(LIST)\ndef add(list) = list << 's'", "Go.new.tap(&:go).got", "\"s\"")
value.("k_frozen_inside", "LIST = ['a'].freeze\ndef got = LIST.first.size\ndef go = LIST.each { |one| one.define_singleton_method(:size) { 's' } }", "Go.new.tap(&:go).got", "\"s\"")

only = ENV.fetch("ONLY", "j_right").split(",")
picked = FORMS.select { |name, _| only.any? { |one| name.match?(/\A(?:#{one})\z/) } }
SEED = "$given = nil; require \"net/http\"; require \"action_controller\""
# The Shop holds the types of presence and in? away by a gem and a module of its own, so QUIET names a file of cases
# whose Shop has neither (test/probes/kept-values/control_shop_cases.rb).
quiet = ENV["QUIET"] ? Module.new.then { |one| one.module_eval(File.read(ENV["QUIET"])); one::SHOP["write"] } : {}
SHOP = { "write" => quiet.merge(picked.values.map(&:first).inject { |one, two| one.merge(two) { |_, above, below| above.delete_suffix("end\n") + below.lines.drop(2).join } }), "insert" => picked.keys.all? { _1.start_with?("w_") } ? [] : [["config/application.rb", "require \"action_mailer/railtie\"", "require \"active_job/railtie\"\n"]] }.freeze
CASES = picked.map { |name, (_, _, value, target)| [name, value, value, target] }.freeze
