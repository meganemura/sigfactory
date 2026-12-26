# Methods that a macro of the app's own makes, whose code means another thing
# behind the call of the macro than in it: a constant that the module around
# the macro has, and a local that the block has among its parameters.
# [name, nil, run-time value, target]
SHOP = { "write" => {
  "app/models/memo3.rb" => "module Memo3\n  def mk3(name, zed:)\n    define_method(:\"\#{name}\") do |;y|\n      y\n    end\n  end\nend\n",
  "app/models/k3.rb" => "class K3 < ApplicationRecord\n  self.table_name = \"customers\"\n  extend Memo3\n  def y = 'a'\n  mk3 :body, zed: :one\nend\n",
  "app/models/memo13.rb" => "module Memo13\n  def mk13(name, zed:)\n    define_method(:\"\#{name}\") do |x = 1; kept|\n      kept\n    end\n  end\nend\n",
  "app/models/k13.rb" => "class K13 < ApplicationRecord\n  self.table_name = \"customers\"\n  extend Memo13\n  def kept = 1\n  mk13 :body, zed: :one\nend\n",
  "app/models/concerns/memo1.rb" => "module Memo1\n  extend ActiveSupport::Concern\n  class Coupon\n  end\n  class_methods do\n    def mk1(name)\n      class_eval <<~CODE, __FILE__, __LINE__ + 1\n        def \#{name} = Coupon.new\n      CODE\n    end\n  end\nend\n",
  "app/models/k1.rb" => "class K1 < ApplicationRecord\n  self.table_name = \"customers\"\n  include Memo1\n  mk1 :body1\nend\n",
  "app/models/memo6.rb" => "module Memo6\n  class Coupon\n  end\n  def mk6(name)\n    class_eval <<~CODE, __FILE__, __LINE__ + 1\n      def \#{name} = Coupon.new\n    CODE\n  end\nend\n",
  "app/models/k6.rb" => "class K6 < ApplicationRecord\n  self.table_name = \"customers\"\n  extend Memo6\n\n  mk6 :body\nend\n",
  "app/models/memo8.rb" => "module Memo8\n  class Integer\n    def self.sqrt(_) = 'a'\n  end\n  def mk8(name)\n    class_eval <<~CODE, __FILE__, __LINE__ + 1\n      def \#{name} = Integer.sqrt(4)\n    CODE\n  end\nend\n",
  "app/models/k8.rb" => "class K8 < ApplicationRecord\n  self.table_name = \"customers\"\n  extend Memo8\n\n  mk8 :body\nend\n",
  "app/models/memo7.rb" => "module Memo7\n  class String\n  end\n  def mk7(name)\n    class_eval <<~CODE, __FILE__, __LINE__ + 1\n      def \#{name} = String.new\n    CODE\n  end\nend\n",
  "app/models/k7.rb" => "class K7 < ApplicationRecord\n  self.table_name = \"customers\"\n  extend Memo7\n\n  mk7 :body\nend\n",
  "app/models/memo0.rb" => "module Memo0\n  class Coupon\n  end\n  def mk0(name, kind)\n    class_eval <<~CODE, __FILE__, __LINE__ + 1\n      def \#{name} = \#{kind}.new\n    CODE\n  end\nend\n",
  "app/models/k0.rb" => "class K0 < ApplicationRecord\n  self.table_name = \"customers\"\n  extend Memo0\n\n  mk0 :body, :Coupon\nend\n"
} }.freeze
CASES = [
  ["K3 a block-local name among the parameters", nil, "nil", "K3#body"],
  ["K13 a block-local name behind an optional parameter", nil, "nil", "K13#body"],
  ["K1 a constant of the concern in a string", nil, "Instance[%w[Memo1::Coupon Object Kernel BasicObject]]", "K1#body1"],
  ["K6 a constant of the module in a string", nil, "Instance[%w[Memo6::Coupon Object Kernel BasicObject]]", "K6#body"],
  ["K8 a constant of the module that Ruby has too, called", nil, "\"a\"", "K8#body"],
  ["K7 a constant of the module that Ruby has too", nil, "Instance[%w[Memo7::String Object Kernel BasicObject]]", "K7#body"],
  ["K0 a constant of the module by the symbol", nil, "Instance[%w[Memo0::Coupon Object Kernel BasicObject]]", "K0#body"]
].freeze
