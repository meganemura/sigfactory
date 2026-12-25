# A module of the app says a name, and a macro makes a method of the same name on the class itself, which Ruby finds first. Each class has names of its own.
rec = ->(k, lines, on = "customers") { "class #{k} < ApplicationRecord\n  self.table_name = \"#{on}\"\n#{lines.gsub(/^/, "  ")}\nend\n" }
con = ->(word, meths) { "module Zc#{word}\n  extend ActiveSupport::Concern\n#{meths}end\n" }
klass = ->(name, args = "") { "  class_methods do\n    def #{name}(*#{args}) = 7\n  end\n" }
inst = ->(name) { "  def #{name}(*) = 7\n" }
ways = {
  # word => [methods of the concern, the body of the class, a call, plain?]
  "za" => [klass.("find_by_password_reset_token"), "has_secure_password validations: false", "Zma.find_by_password_reset_token(\"x\")"],
  "zb" => [klass.("zbscope"), "scope :zbscope, -> { where(id: 1) }", "Zmb.zbscope"],
  "zc" => [klass.("zcset") + inst.("zcset"), "class_attribute :zcset, default: \"a\"", "Zmc.zcset"],
  "zd" => [inst.("zdset"), "class_attribute :zdset, default: \"a\"", "Zmd.new.zdset"],
  "ze" => [klass.("zeset"), "mattr_accessor :zeset, default: \"a\"", "Zme.zeset"],
  "zf" => [inst.("zfset"), "mattr_accessor :zfset, default: \"a\"", "Zmf.new.zfset"],
  "zg" => [inst.("zgset"), "attr_accessor :zgset", "Zmg.new.tap { |r| r.zgset = \"a\" }.zgset"],
  "zh" => [inst.("to_param"), "delegate :to_param, to: :class", "(Zmh.new.to_param rescue \"a\")"],
  "zi" => [inst.("zilen"), "delegate :size, to: :name, prefix: :zi\ndef name = \"ab\"\nalias_method :zilen, :name", "Zmi.new.zilen"],
  "zj" => [klass.("zjs"), "enum :name, { zja: \"a\", zjb: \"b\" }, scopes: true", "Zmj.zja.class"],
  "zk" => [klass.("zka"), "enum :name, { zka: \"a\", zkb: \"b\" }", "Zmk.zka"],
  "zl" => [klass.("names"), "enum :name, { zla: \"a\", zlb: \"b\" }", "Zml.names"],
  "zm" => [inst.("zma?"), "enum :name, { zma: \"a\", zmb: \"b\" }", "Zmm.new(name: \"zma\").zma?"],
  "zn" => [inst.("znother"), "alias_attribute :znother, :name", "Zmn.new(name: \"a\").znother"],
  "zo" => [inst.("name"), "", "Zmo.new(name: \"a\").name"],
  "zp" => [inst.("orders"), "has_many :orders, foreign_key: :customer_id", "Zmp.new.orders"],
  "zq" => [inst.("zqset"), "store_accessor :name, :zqset", "(Zmq.new.zqset rescue 7)"],
  "zr" => [inst.("regenerate_name"), "has_secure_token :name", "Zmr.new(name: \"a\").tap { |r| r.define_singleton_method(:update!) { |*, **| true } }.regenerate_name"],
  "zs" => [inst.("zslen"), "attribute :zslen, :string, default: \"a\"", "Zms.new.zslen"],
  "zt" => [klass.("generate_unique_secure_token"), "has_secure_token :name", "Zmt.generate_unique_secure_token"],
  "zu" => [inst.("authenticate"), "has_secure_password validations: false\nalias_attribute :password_digest, :name", "Zmu.new.authenticate(\"x\")"],
  "zv" => [klass.("find_signed"), "", "Zmv.find_signed(\"x\")"],
  "zw" => [klass.("first"), "", "Zmw.first"],
  "zx" => [inst.("zxone"), "define_model_callbacks :zxa rescue nil\ndelegate :size, to: :class, prefix: :zxone\nalias zxone id", "Zmx.new(id: 3).zxone.to_s"],
  "zy" => [klass.("human_attribute_name"), "", "Zmy.human_attribute_name(:id)"],
  "zz" => [inst.("saved?"), "define_model_callbacks :zother\nattr_reader :saved?.to_s.delete(\"?\").to_sym", "Zmz.new.saved?"]
}
files = {}
ways.each do |word, (concern, body, _)|
  files["app/models/concerns/zc#{word}.rb"] = con.(word, concern)
  files["app/models/zm#{word[1]}.rb"] = rec.("Zm#{word[1]}", "include Zc#{word}\n#{body}")
end
qq = "class Qq\n" + ways.map { |word, (_, _, call)| "  def #{word}_q = #{call}\n" }.join + "end\n"
gem = File.exist?("lib/bcrypt.rb")
bcrypt = "require \"digest\"\nmodule BCrypt\n  class Engine\n    MIN_COST = 4\n    def self.cost = MIN_COST\n  end\n  class Password < String\n    def self.create(secret, cost: nil) = new(Digest::SHA256.hexdigest(secret))\n    def is_password?(secret) = to_s == Digest::SHA256.hexdigest(secret)\n    def salt = self[0, 29]\n  end\nend\n"
[["macros", files.merge("lib/bcrypt.rb" => bcrypt, "app/services/qq.rb" => qq), "Qq"]]
