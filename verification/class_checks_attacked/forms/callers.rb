# frozen_string_literal: true

src = File.read(File.join(__dir__, "in_one_method.rb")).gsub("SHOW =", "OLD_SHOW =").gsub("WRITE =", "OLD =").sub(/^RUNNER = .*\z/m, "")
eval(src)
SHOW = %w[wide body]
WRITE = OLD.slice("app/models/vip.rb", "app/models/tagged.rb", "app/models/wide.rb").merge(
 "app/models/callers.rb" => OLD["app/models/callers.rb"].sub(/    gate = Gate.new.*?(?=  end\n)/m, "").sub("  def run\n", "  def self.shelved = [Rails.cache.write(\"g\", Wide.new), Rails.cache.write(\"b\", Body.new)]\n  def run\n"),
 "app/models/body.rb" => <<~R)
class Body
  def any_record(row)
    raise TypeError unless ActiveRecord::Base === row
    row.email if row.has_attribute?(:email)
  end
  def app_record(row)
    raise TypeError unless ApplicationRecord === row
    row.respond_to?(:email) ? row.email : nil
  end
  def app_record_sure(row)
    raise TypeError unless ApplicationRecord === row
    row.email
  end
  def vip_mail(row)
    raise TypeError unless Vip === row
    row.label
  end
  def rows(row)
    raise TypeError unless Enumerable === row
    row.size
  end
  def narrowed(row)
    raise TypeError unless ApplicationRecord === row
    case row
    when Customer then row.email
    when Order then row.customer
    end
  end
  def hashy(row)
    raise TypeError unless Hash === row
    row[:a].foo
  end
  def listy(row)
    raise ArgumentError unless row.is_a?(Array)
    row.first.foo
  end
  def callable(row)
    raise ArgumentError unless Proc === row
    row.call(1)
  end
  def klass(row)
    raise ArgumentError unless Class === row
    row.first!
  end
end
R
WRITE["app/models/tagged.rb"] = "class Tagged\n  include Vip\n  def label = \"a\"\nend\n"
