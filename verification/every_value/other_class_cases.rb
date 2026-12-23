# frozen_string_literal: true

# A value of one class that answers for another: ActiveSupport::TimeWithZone
# says that it is a Time, ActiveSupport::Duration that it is a number, and
# Mime::NullType that it is nil. Each def gives the value back after a test,
# and `rails runner` with this file's name prints the class it has.
FORMS = {
  "is_a? Time" => ["v.is_a?(Time) ? v : 1", "Time.current"], "Time ===" => ["Time === v ? v : 1", "Time.current"], "when Time" => ["case v\n    when Time then v\n    end", "Time.current"], "in Time" => ["case v\n    in Time then v\n    else 1\n    end", "Time.current"],
  "a guard" => ["return 1 unless v.is_a?(Time)\n    v", "Time.current"], "in a list" => ["v.is_a?(Time) ? [v] : []", "Time.current"], "is_a? Integer" => ["v.is_a?(Integer) ? v : nil", "5.minutes"], "kind_of? Numeric" => ["v.kind_of?(Numeric) ? v : nil", "5.minutes"], "instance_of? Integer" => ["v.instance_of?(Integer) ? v : nil", "5.minutes"],
  "when Integer (right)" => ["case v\n    when Integer then v\n    end", "5.minutes"], "nil?" => ["v.nil? ? v : 1", "Mime::Type.lookup_by_extension(:none) || Mime::NullType.instance"], "a string (right)" => ["v.is_a?(String) ? v : nil", "\"a\""]
}.freeze
if defined?(Rails) && Rails.respond_to?(:application) && Rails.application
  FORMS.each do |name, (body, value)|
    given = Object.new.instance_eval("def self.ask(v)\n#{body}\nend\nself", __FILE__, __LINE__).ask(eval(value)) # rubocop:disable Security/Eval
    puts "#{name}: #{given.class} #{"of #{given.first.class}" if given.is_a?(Array)}"
  end
end
SHOP = { "write" => FORMS.values.each_with_index.to_h { |(body, _), at| ["app/models/other#{at}.rb", "class Other#{at}\n  def ask(v)\n    #{body}\n  end\nend\n"] } }.freeze
CASES = FORMS.keys.each_with_index.map { |name, at| [name, nil, "nil", "Other#{at}#ask"] }.freeze
