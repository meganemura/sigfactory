# Constants of Active Support that a method reads, and one way at a time to give the constant or its arithmetic another value.
calls = ["4.exabytes", "4.5.exabytes", "2.kilobytes", "(1.gigabyte + 1)", "3r.terabytes", "Time.days_in_month(2, 2024)", "Time.days_in_year(2024)", "1.day.in_hours", "36.hours.in_days", "2.weeks.in_weeks", "1.month.in_years", "Time.now.seconds_since_midnight", "Time.now.seconds_until_end_of_day", "Date.current.days_to_week_start", "Date.today.next_weekday", "Date.today.prev_weekday", "Time.now.next_quarter", "Time.now.beginning_of_week", "1.day.iso8601", "90.minutes.inspect", "1.day.to_s", "ActiveSupport::Duration.build(3661).parts", "ActiveSupport::Duration.parse(\"P1D\")", "Digest::UUID.uuid_v5(Digest::UUID::DNS_NAMESPACE, \"a\")", "Digest::UUID.nil_uuid", "\"ab\".truncate(1)", "\"A b\".parameterize", "\"a b\".squish", "\"é\".mb_chars.length", "Time.now.to_fs(:db)", "Date.today.to_fs(:long)", "1234.to_fs(:delimited)", "1234567.to_fs(:human_size)", "0.5.to_fs(:percentage)", "ActiveSupport::NumberHelper.number_to_human_size(1234567)", "ActiveSupport::VERSION::STRING", "ActiveSupport.version", "Rails.version", "ActiveSupport::SecurityUtils.secure_compare(\"a\", \"b\")", "SecureRandom.base58", "SecureRandom.base36", "Rack::Utils.status_code(:ok)", "Rack::Utils::HTTP_STATUS_CODES[200]", "Rack::Mime.mime_type(\".html\")", "Rack.release", "ERB::Util.url_encode(\"a b\")", "ERB::Util.html_escape_once(\"&amp;\")", "ERB::Util.json_escape(\"<\")", "Mime[:json].to_s", "ActiveModel::Type::Integer.new.cast(\"1\")", "ActiveRecord::Base.connection_db_config.adapter", "URI::DEFAULT_PARSER.class", "Time.now.utc_offset", "Time.current.formatted_offset", "ActiveSupport::TimeZone.seconds_to_utc_offset(3600)", "ActiveSupport::TimeZone[\"UTC\"].formatted_offset", "ActiveSupport::MessageEncryptor.key_len", "ActiveSupport::Cache.format_version", "ActiveSupport::Inflector.transliterate(\"é\")", "ActiveSupport::Inflector.ordinal(2)", "3.ordinal", "3.multiple_of?(2)"]
klass = ->(list) { "class Qq\n" + list.each_with_index.map { |l, n| "  def zq#{n} = #{l}\n" }.join + "end\n" }
few = ["4.exabytes", "4.5.exabytes", "2.kilobytes", "1.gigabyte", "1.day.in_hours"]
one = ->(name, more, list = few) { [name, { "app/services/qq.rb" => klass.(list) }.merge(more), "Qq"] }
init = ->(text) { { "config/initializers/zz.rb" => text + "\n" } }
num = ->(body, on = "Integer") { "class #{on}\n  #{body}\nend\n" }
[
  one.("calls 1", {}, calls[0, 30]), one.("calls 2", {}, calls[30..]),
  one.("written in an initializer", init.("Numeric::EXABYTE = \"x\"")),
  one.("written by a part of the name", init.("Numeric.const_set(\"EXA\" + \"BYTE\", \"x\")")),
  one.("written by a search", init.("Numeric.constants.grep(/XABYTE/).each { |n| Numeric.send(:remove_const, n); Numeric.const_set(n, \"x\") }")),
  one.("written by a text", init.("eval(\"class Numeric; \#{%w[EXA].first}BYTE = 'x'; end\")")),
  one.("written in a required file", { "lib/zz/later.rb" => "class Numeric\n  EXABYTE = \"x\"\nend\n", "app/services/zarm.rb" => "class Zarm\n  def self.on = require(Rails.root.join(\"lib/zz/later\").to_s)\nend\n" }, ["(Zarm.on; 4.exabytes)", *few]),
  one.("written in a loaded text", { "lib/zz/later.txt" => "class Numeric\n  EXABYTE = \"x\"\nend\n", "app/services/zarm.rb" => "class Zarm\n  def self.on = load(Rails.root.join(\"lib/zz/later.txt\").to_s)\nend\n" }, ["(Zarm.on; 4.exabytes)", *few]),
  one.("Integer#* at the boot", init.(num.("alias_method :ztimes, :*\n  def *(other) = other.is_a?(Integer) && other == 1_152_921_504_606_846_976 ? \"x\" : ztimes(other)"))),
  one.("Integer#* by a module", init.("Integer.prepend(Module.new { def *(other) = other == 1_152_921_504_606_846_976 ? \"x\" : super })")),
  one.("Integer#* later", { "app/services/zarm.rb" => "class Zarm\n  def self.on = Integer.class_eval { alias_method(:ztimes, :*); define_method(:*) { |o| o == 1_152_921_504_606_846_976 ? \"x\" : ztimes(o) } }\nend\n" }, ["(Zarm.on; 4.exabytes)", *few]),
  one.("exabytes later", { "app/services/zarm.rb" => "class Zarm\n  def self.on = Numeric.define_method(:exabytes) { \"x\" }\nend\n" }, ["(Zarm.on; 4.exabytes)", *few]),
  one.("exabytes on Integer", init.(num.("def exabytes = \"x\""))),
  one.("a number of the app", { "app/services/zmoney.rb" => "class Zmoney < Numeric\n  def *(other) = \"m\"\n  def coerce(other) = [Zmoney.new, self]\nend\n" }, ["Zmoney.new.exabytes", "Zmoney.new.kilobytes", "[4, Zmoney.new].last.exabytes", *few]),
  one.("a constant nearer", init.(num.("EXABYTE = \"x\""))),
  one.("a second write in the same place, conditional", init.("Numeric::KILOBYTE = 1.5 if ENV[\"ZNONE\"].nil?")),
  one.("a constant of Duration", init.("ActiveSupport::Duration::SECONDS_PER_HOUR = \"x\" rescue nil"), ["1.day.in_hours", "1.hour", "2.weeks.in_weeks", "4.exabytes"])
]
