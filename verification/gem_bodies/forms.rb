# Each form: a small invented program whose value the reader of gem bodies takes from the booted app.
# name, the place that is asked, the expression that gives its value, the text of the app, other files, the environment
FORMS = []
def form(name, place, run, text, files: {}, env: "development") = FORMS << { name:, place:, run:, text:, files:, env: }

# --- the environment of the boot against another one
form "a_control", "ACtl#get", "ACtl.new.get", 'class ACtlA; def fetch = "s"; end; class ACtl; CLIENT = ACtlA; def get = CLIENT.new.fetch; end'
form "a_const_module", "AMod#get", "AMod.new.get", 'class AModR; def fetch = 7; end; class AModF; def fetch = "s"; end
class AMod; CLIENT = Rails.env.production? ? AModR : AModF; def get = CLIENT.new.fetch; end', env: "production"
form "a_const_list", "ALst#get", "ALst.new.get", 'class ALst; LIST = [Rails.env.production? ? 7 : "s"].freeze; def get = LIST.first; end', env: "production"
form "a_mattr_module", "AMat#get", "AMat.new.get", 'class AMatR; def fetch = 7; end; class AMatF; def fetch = "s"; end
class AMat; mattr_accessor :gateway, default: AMatF; def get = gateway.new.fetch; end', files: { "config/initializers/a_mat.rb" => 'Rails.application.config.to_prepare { AMat.gateway = AMatR } if Rails.env.production?' }, env: "production"
form "a_def", "ADef#get", "ADef.new.get", 'class ADef; if Rails.env.production? ; def price = 7; else; def price = "s"; end; def get = price; end', env: "production"
form "a_prepend", "APre#get", "APre.new.get", 'module APreP; def price = 7; end; class APre; def price = "s"; prepend APreP if Rails.env.production?; def get = price; end', env: "production"
form "a_super", "ASup#get", "ASup.new.get", 'class ASupR; def price = 7; end; class ASupF; def price = "s"; end; class ASup < (Rails.env.production? ? ASupR : ASupF); def get = price; end', env: "production"
form "a_defined", "ADfd#get", "ADfd.new.get", 'module ADfdX; end unless Rails.env.production?
class ADfd; def get = defined?(::ADfdX); end', env: "production"
form "a_method_defined", "AMdf#get", "AMdf.new.get", 'class AMdfX; def dev = 1 unless Rails.env.production?; end
class AMdf; def get = AMdfX.method_defined?(:dev) ? "s" : 7; end', env: "production"
form "a_cache", "ACch#get", "ACch.new.get", 'class ACch; def get = Rails.cache; end', files: { "config/environments/production.rb" => "Rails.application.configure { config.cache_store = :memory_store }" }, env: "production"
form "a_queue", "AQue#get", "AQue.new.get", 'class AQue; def get = ActionMailer::Base.delivery_method; end'

# --- definitions after the boot, or that the boot did not load
form "b_control", "BCtl#get", "BCtl.new.get", 'class BCtl; def price = "s"; def get = price; end'
form "b_define", "BDef#get", "(BDef.install; BDef.new.get)", 'class BDef; def self.install = define_method(:price) { 7 }; def price = "s"; def get = price; end'
form "b_prepend", "BPre#get", "(BPre.install; BPre.new.get)", 'module BPreP; def price = 7; end; class BPre; def self.install = prepend(BPreP); def price = "s"; def get = price; end'
form "b_extend", "BExt#get", "(BExtU.new.make.get)", 'module BExtP; def price = 7; end; class BExt; def price = "s"; def get = price; end; class BExtU; def make = BExt.new.extend(BExtP); end'
form "b_string", "BStr#get", "(BStr.install; BStr.new.get)", 'class BStr; def self.install = class_eval("def price = 7"); def price = "s"; def get = price; end'
form "b_load", "BLod#get", "(BLod.install; BLod.new.get)", 'class BLod; def self.install = load(Rails.root.join("script/b_lod.rb")); def price = "s"; def get = price; end', files: { "script/b_lod.rb" => "class BLod; def price = 7; end" }
form "b_class_new", "BNew#get", "BNewU.new.make.get", 'class BNew; def price = "s"; def get = price; end; class BNewU; def make = Class.new(BNew) { def price = 7 }.new; end'
form "b_unloaded_sub", "BUnl#get", "(load(Rails.root.join('script/b_unl.rb')); BUnlSub.new.get)", 'class BUnl; def price = "s"; def get = price; end', files: { "script/b_unl.rb" => "class BUnlSub < BUnl; def price = 7; end" }
form "b_singleton", "BSin#get", "BSinU.new.make.get", 'class BSin; def price = "s"; def get = price; end; class BSinU; def make = BSin.new.tap { |x| def x.price = 7 }; end'
form "b_class_below", "BCls#get", "BClsSub.new.get", 'class BCls; def self.label = "s"; def get = self.class.label; end; class BClsSub < BCls; def self.label = 7; end'
form "b_self_below", "BSlf.get", "BSlfSub.get", 'class BSlf; def self.label = "s"; def self.get = label; end; class BSlfSub < BSlf; def self.label = 7; end'
form "b_gem_late", "BGem#get", "(BGem.install; BGem.new.get)", 'module BGemP; def deduplicate? = 7; end
class BGem; def self.install = ActiveSupport::ExecutionWrapper.singleton_class.prepend(Module.new { def active_key = 7 }); def get = ActiveSupport::ExecutionWrapper.active_key; end'
form "b_is_a", "BIsa#get", "BIsa.new.get", 'module BIsaM; end; class BIsaX; def initialize(n) = @n = n; end; class BIsa; def get; x = BIsaX.new(1); x.extend(BIsaM); x.is_a?(BIsaM) ? 7 : "s"; end; end'
form "b_try", "BTry#get", "(BTry.install; BTry.new.get)", 'class BTryX; def initialize(n) = @n = n; end; class BTry; def self.install = BTryX.define_method(:extra) { 7 }; def get = BTryX.new(1).try(:extra); end'

# --- values of Current
cur = ->(n, body: "", attr: "attribute :word") { "class #{n}Cur < ActiveSupport::CurrentAttributes; #{attr}; #{body}; end; class #{n}; def get = #{n}Cur.word; def first(s) = (#{n}Cur.word = \"s\"); end\n" }
c = ->(name, n, put, **o, &b) { form name, "#{n}#get", "(#{n}U.new.put; #{n}.new.get)", cur.(n, **o) + "class #{n}U; #{put}; end" }
c.("c_control", "CCtl", "def put = (CCtlCur.word = nil)")
c.("c_control_seen", "CSee", "def put = (CSeeCur.word = 7)")
c.("c_set", "CSet", "def put = CSetCur.set(word: 7) { return CSet.new.get }")
FORMS.last[:run] = "CSetU.new.put"
s = ->(name, n, put, files: {}, **o) { form name, "#{n}#get", "#{n}U.new.put", cur.(n, **o) + "class #{n}U; #{put}; end", files: }
s.("c_set_splat", "CSpl", "def put(h = { word: 7 }) = CSplCur.set(**h) { CSpl.new.get }")
s.("c_set_hash", "CHsh", "def put(h = { word: 7 }) = CHshCur.set(h) { CHsh.new.get }")
s.("c_set_braces", "CBrc", "def put = CBrcCur.set({ word: 7 }) { CBrc.new.get }")
s.("c_set_lines", "CLin", "def put\nCLinCur.set(\n word: 7\n) { CLin.new.get }\nend")
s.("c_with", "CWth", "def put = CWthCur.instance.with(word: 7) { CWth.new.get }")
c.("c_local", "CLoc", "def put; c = CLocCur; c.word = 7; end")
c.("c_instance", "CIns", "def put = (CInsCur.instance.word = 7)")
c.("c_send", "CSnd", "def put = { word: 7 }.each { |k, v| CSndCur.public_send(\"\#{k}=\", v) }")
c.("c_multi", "CMul", "def put; CMulCur.word, x = 7, 1; x; end")
c.("c_method", "CMth", "def put = CMthCur.method(:word=).call(7)")
c.("c_attributes", "CAtr", "def put = CAtrCur.instance.attributes[:word] = 7")
c.("c_alias", "CAli", "def put = (CAliCur.term = 7)", body: "alias_method :term=, :word=; def self.term=(v); instance.term = v; end")
c.("c_writer_super", "CSup", "def put = (CSupCur.word = \"four\")", body: "def word=(v); super(v.size); end")
form "c_default", "CDef#get", "CDef.new.get", cur.("CDef", attr: "attribute :word, default: 7")
c.("c_resets", "CRes", "def put = CResCur.reset", body: "resets { self.word = 7 }")
c.("c_list", "CLst", "def put; CLstCur.words = [\"a\"]; CLstCur.words.unshift(7); end", attr: "attribute :word, :words")
FORMS.last[:text] << "\nclass CLst; def get = CLstCur.words.first; end"
form "c_script", "CScr#get", "(load(Rails.root.join('script/c_scr.rb')); CScr.new.get)", cur.("CScr"), files: { "script/c_scr.rb" => "CScrCur.word = 7" }
form "c_template", "CTpl#get", "(ApplicationController rescue 0; ActionView::Base.with_empty_template_cache.with_view_paths([Rails.root.join('app/views').to_s]).render(template: 'c_tpl/show'); CTpl.new.get)", cur.("CTpl"), files: { "app/views/c_tpl/show.html.erb" => "<% CTplCur.word = 7 %>" }

# --- instance variables and writers
iv = ->(n, extra = "") { "class #{n}; attr_accessor :word; def initialize = @word = \"s\"; def get = word; #{extra}; end\n" }
d = ->(name, n, put, extra: "", files: {}, run: nil) { form name, "#{n}#get", run || "(x = #{n}.new; #{n}U.new.put(x); x.get)", iv.(n, extra) + "class #{n}U; #{put}; end", files: }
d.("d_control", "DCtl", "def put(x) = x")
d.("d_control_seen", "DSee", "def put(x) = (x.word = 7)")
d.("d_send", "DSnd", 'def put(x) = { word: 7 }.each { |k, v| x.public_send("#{k}=", v) }')
form "d_send_elsewhere", "DElsw#get", "(x = DElsw.new; DElswU.new.put(x); x.get)", iv.("DElsw"), files: { "app/services/gf_d_send_elsewhere_u.rb" => "class DElswU\ndef put(x) = { word: 7 }.each { |k, v| x.public_send(\"\#{k}=\", v) }\nend" }
d.("d_method", "DMth", "def put(x) = x.method(:word=).call(7)")
d.("d_symbol", "DSym", "def put(x) = x.send(:word=, 7)")
d.("d_ivar_set", "DIvs", "def put(x) = x.instance_variable_set(:@word, 7)")
d.("d_allocate", "DAll", "def make = DAll.allocate", run: "DAllU.new.make.get")
d.("d_multi", "DMul", "def put(x); x.word, y = 7, 1; y; end")
d.("d_with", "DWth", "def put(x) = x.with(word: 7) { x.get }", run: "DWthU.new.put(DWth.new)")
d.("d_instance_eval", "DEvl", "def put(x) = x.instance_eval { @word = 7 }")
d.("d_alias", "DAli", "def put(x) = (x.term = 7)", extra: "alias_method :term=, :word=")
d.("d_script", "DScr", "def put(x) = x", files: { "script/d_scr.rb" => "$d_scr.word = 7" }, run: "($d_scr = DScr.new; load(Rails.root.join('script/d_scr.rb')); $d_scr.get)")
d.("d_removed", "DRem", "def put(x) = x.forget", extra: "def forget = remove_instance_variable(:@word)")
d.("d_define_method", "DDfm", "def put(x) = x.fill", extra: "define_method(:fill) { @word = 7 }")
d.("d_string", "DStr", "def put(x) = x.fill", extra: 'class_eval("def fill = @word = 7")')
d.("d_late_below", "DLat", "def make = Class.new(DLat) { def initialize = @word = 7 }.new", run: "DLatU.new.make.get")
form "d_no_super", "DNos#get", "DNosSub.new.get", iv.("DNos") + "class DNosSub < DNos; def initialize; end; end"
form "d_early", "DEar#get", "DEar.new.seen", 'class DEar; attr_reader :word, :seen; def initialize; @seen = [get]; @seen = @seen.first; @word = "s"; end; def get = word; end'
form "d_operator", "DOpe#get", "(x = DOpe.new; DOpeU.new.put(x); x.get)", 'class DOpe; attr_accessor :day; def initialize = @day = Date.new(2026, 1, 1); def get = day; end; class DOpeU; def put(x) = x.day -= Date.new(2025, 1, 1); end'
form "d_shift_write", "DShf#get", "(x = DShf.new; x.word = 2; DShfU.new.put(x); x.get)", 'class DShf; attr_accessor :word; def get = word; end; class DShfU; def put(x) = x.word **= -1; def one(x) = (x.word = 1); end'
form "d_class_body", "DBod.get", "DBod.get", 'class DBod; @word = 7; class << self; attr_reader :word; def fill = @word = "s"; def get = word; end; end'
form "d_class_body_kept", "DKep.get", "DKep.get", 'class DKep; class << self; attr_accessor :word; def fill = @word = "s"; def get = word; end; self.word = 7; end'

# --- values a class holds and changes while it runs
form "e_mattr_late", "EMat#get", "(EMatU.new.put; EMat.new.get)", 'class EMatR; def fetch = 7; end; class EMatF; def fetch = "s"; end; class EMat; mattr_accessor :gateway, default: EMatF; def get = gateway.new.fetch; end; class EMatU; def put = EMat.gateway = EMatR; end'
form "e_class_attribute", "EAtr#get", "(EAtrU.new.put; EAtr.new.get)", 'class EAtrR; def fetch = 7; end; class EAtrF; def fetch = "s"; end; class EAtr; class_attribute :gateway, default: EAtrF; def get = gateway.new.fetch; end; class EAtrU; def put = EAtr.gateway = EAtrR; end'
form "e_class_attribute_below", "EBel#get", "EBelSub.new.get", 'class EBelR; def fetch = 7; end; class EBelF; def fetch = "s"; end; class EBel; class_attribute :gateway, default: EBelF; def get = gateway.new.fetch; end; class EBelSub < EBel; self.gateway = EBelR; end'
form "e_const_set", "ECon#get", "(ECon.install; ECon.new.get)", 'class EConR; def fetch = 7; end; class EConF; def fetch = "s"; end; class ECon; CLIENT = EConF; def self.install = (remove_const(:CLIENT); const_set(:CLIENT, EConR)); def get = CLIENT.new.fetch; end'
form "e_list_late", "ELis#get", "(ELis.install; ELis.new.get)", 'class ELis; LIST = [["s"]].freeze; def self.install = LIST.first.unshift(7); def get = LIST.first.first; end'
FORMS.each { |f| next unless f[:name].start_with?("d_"); n = f[:place][/\w+/].downcase
  %i[run text].each { |k| f[k] = f[k].gsub(/\bword\b/, "#{n}_word") }; f[:files] = f[:files].transform_values { _1.gsub(/\bword\b/, "#{n}_word") } }
# The same with a reader alone: main types no variable that has a public writer, so its other checks show only here
FORMS.select { |f| %w[d_control d_ivar_set d_allocate d_instance_eval d_removed d_define_method d_string d_no_super d_late_below].include?(f[:name]) }.each { |f|
  n = f[:place][/\w+/]; g = f.transform_values { |v| String === v ? v.gsub(/\b#{n}/, "R#{n}").gsub(/\b#{n.downcase}_word/, "r#{n.downcase}_word").sub("attr_accessor", "attr_reader") : v }
  FORMS << g.merge(name: "r" + f[:name]) }
