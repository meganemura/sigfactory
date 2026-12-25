# More ways in which a class of the app gets a class method of a name that a concern, or a class above, gives too. Each form has names of its own.
# For verification/constant_elements/shop_groups.rb: what Ruby gives stands beside the type of each method of Qr. The concern's gives 7.
rec = ->(k, lines, up = "ApplicationRecord") { "class #{k} < #{up}\n#{"  self.table_name = \"customers\"\n" if up == "ApplicationRecord"}#{lines.gsub(/^/, "  ")}\nend\n" }
con = ->(word, name) { "module Yc#{word}\n  extend ActiveSupport::Concern\n  class_methods do\n    def #{name}(*) = 7\n  end\nend\n" }
ways = {
  # word => [name, the body of the class, a call, files of its own]
  "a" => ["yanone", "", "Yma.yanone"],
  "b" => ["not_yba", "enum :name, { yba: \"a\", ybb: \"b\" }", "Ymb.not_yba"],
  "c" => ["yca_kind", "enum :name, { yca: \"a\", ycb: \"b\" }, suffix: :kind", "Ymc.yca_kind"],
  "d" => ["ydscope", "scope :ydscope, -> { where(id: 1) }", "Ymd.all.ydscope"],
  "e" => ["yescope", "scope :yescope, -> { where(id: 1) }", "Ymekid.yescope", { "app/models/ymekid.rb" => rec.("Ymekid", "", "Yme") }],
  "f" => ["yfscope", "define_singleton_method(:yfscope) { \"a\" }", "Ymf.yfscope"],
  "g" => ["ygname", "singleton_class.attr_accessor :ygname", "Ymg.ygname"],
  "h" => ["yhname", "class << self\n  delegate :yhname, to: :superclass_of\n  def superclass_of = Struct.new(:yhname).new(\"a\")\nend", "Ymh.yhname"],
  "i" => ["yiname", "singleton_class.alias_method :yiname, :name", "Ymi.yiname"],
  "j" => ["yjname", "extend Yjmore", "Ymj.yjname", { "app/models/concerns/yjmore.rb" => "module Yjmore\n  def yjname(*) = \"a\"\nend\n" }],
  "k" => ["ykname", "cattr_accessor :ykname, default: \"a\"", "Ymk.ykname"],
  "l" => ["ylscope", "include Ylscoped", "Yml.ylscope", { "app/models/concerns/ylscoped.rb" => "module Ylscoped\n  extend ActiveSupport::Concern\n  included { scope :ylscope, -> { where(id: 1) } }\nend\n" }],
  "m" => ["ymscope", "%i[ymscope].each { |one| scope one, -> { where(id: 1) } }", "Ymm.ymscope"],
  "n" => ["ynscope", "scope :ynscope, -> { where(id: 1) }", "Ymn.where(id: 2).ynscope"],
  "o" => ["yotypes", "delegated_type :yoable, types: %w[Order], foreign_type: :name, foreign_key: :id", "Ymo.yoable_types"],
  "p" => ["orders", "delegated_type :ypable, types: %w[Order], foreign_type: :name, foreign_key: :id", "Ymp.orders"],
  "q" => ["yqscope", "", "Ymq.yqscope", { "config/initializers/yq.rb" => "Rails.application.config.to_prepare { Ymq.scope(:yqscope, -> { where(id: 1) }) }\n" }],
  "r" => ["yrscope", "", "Ymrkid.yrscope", { "app/models/ymrkid.rb" => rec.("Ymrkid", "scope :yrscope, -> { where(id: 1) }", "Ymr") }],
  "s" => ["ysscope", "scope :ysscope, -> { where(id: 1) }", "Ymskid.ysscope", { "app/models/concerns/yskid.rb" => "module Yskid\n  extend ActiveSupport::Concern\n  class_methods { def ysscope(*) = 7 }\nend\n", "app/models/ymskid.rb" => rec.("Ymskid", "include Yskid", "Yms") }]
}
files = {}
ways.each do |word, (name, body, _, more)|
  files["app/models/concerns/yc#{word}.rb"] = con.(word, name)
  files["app/models/ym#{word}.rb"] = rec.("Ym#{word}", "include Yc#{word}\n#{body}")
  files.merge!(more || {})
end
files["app/services/qr.rb"] = "class Qr\n#{ways.map { |word, (_, _, call)| "  def #{word}_q = #{call}\n" }.join}end\n"
[["more macros", files, "Qr"]]
