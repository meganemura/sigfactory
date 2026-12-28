# Right code only: every finding is a false one (or the line is wrong Ruby).
require "fileutils"
D = ARGV[0]
def w(p, t) = (FileUtils.mkdir_p(File.dirname("#{D}/#{p}")); File.write("#{D}/#{p}", t))
w "app/models/k_note.rb", <<~'R'
  class KNote < ApplicationRecord
    self.table_name = "orders"
    attribute :rank, :integer, default: -> { next_rank }
    enum :kind, { a: 0, b: 1 }, default: :a, prefix: true if false
    validates :note, presence: true, if: -> { total.present? && ready? }
    validates :note, length: { maximum: ->(n) { n.limit } }, unless: :ready?
    validates :note, format: { with: /a/, message: ->(o, data) { "#{o.limit} #{data[:value]}" } }
    validates :note, inclusion: { in: ->(o) { o.names } }
    validates_each(:note) { |record, attr, value| record.errors.add(attr, "x") if value.nil? }
    validate { errors.add(:base, "no") unless ready? }
    validate -> { errors.add(:base, "no") unless ready? }
    before_save { self.note = tidy(note) }
    before_save -> { self.note = tidy(note) }, if: -> { ready? }
    after_create_commit { touch_later }
    after_create_commit -> { touch_later }
    after_commit -> { touch_later }, on: %i[create update]
    around_save ->(rec, blk) { rec.ready?; blk.call }
    after_initialize { @seen = [] }
    after_save(if: :ready?) { seen << limit }
    normalizes :note, with: ->(v) { v.strip.downcase }
    scope :fresh, -> { where(created_at: day.ago..) }
    scope :by, ->(x) { x ? where(note: x) : all }
    scope :pair, -> { fresh.by("a").or(fresh) }
    default_scope { order(:id) }
    broadcasts_to ->(n) { [n, :x] } if respond_to?(:broadcasts_to)
    rescue_from(StandardError) { |e| e } if respond_to?(:rescue_from)
    with_options if: :ready? do
      validates :note, presence: true
      before_save { note }
    end
    with_options(presence: true) { validates :note }
    class << self
      def next_rank = 1
      def day = 1.day
      private def hid = 1
    end
    delegate :size, to: :names
    delegate :next_rank, to: :class
    alias_attribute :memo, :note
    alias_method :limit2, :next_rank
    def limit = 5
    def names = %w[a b]
    def ready? = true
    def seen = @seen
    def ranks = self.class.next_rank
    def memo2 = memo.to_s
    def saved = saved_change_to_note? || note_previously_changed? || will_save_change_to_note?
    def tx = transaction { with_lock { update!(note: "x") } }
    def st = self.class.transaction(requires_new: true) { reload }
    def tidy(s) = s.to_s.squish
    def to_param = "#{id}-#{note.to_s.parameterize}"
    def as_json(options = {}) = super(options).merge("x" => limit)
    def <=>(other) = limit <=> other.limit
    def ==(other) = super && other.limit == limit
    include Comparable
    def cl = self.class.fresh.by("x").map(&:limit).sum
    def ea = self.class.find_each(batch_size: 10) { |x| x.limit }
    def ib = self.class.in_batches(of: 5) { |r| r.update_all(note: "x") }
    def plk = self.class.pluck(:id, :note).to_h
    def grp = self.class.group(:note).count.transform_values { _1 + 1 }.sort_by(&:last).reverse
    def ext = self.class.where(note: nil).extending { def lim = limit(1) }.lim
    def ins = self.class.insert_all([{ note: "x" }])
    private
    def touch_later = touch
  end
R
w "app/models/concerns/k_tagged.rb", <<~'R'
  module KTagged
    extend ActiveSupport::Concern
    included do
      before_save :tagit
      before_save { self.note = tagname }
      after_save -> { tagname }, if: -> { tagname.present? }
      scope :tagged, -> { where(note: "t") }
      scope :tagged2, -> { tagged.limit(2) }
      validates :note, presence: true, if: -> { tagname }
      class_attribute :tag_opts, default: {}
      cattr_accessor :tagcount, default: 0
      delegate :upcase, to: :tagname, prefix: true
      attr_accessor :tagtmp
      const_set(:KX, 1)
    end
    class_methods do
      def tagwith(name, **opts)
        self.tag_opts = tag_opts.merge(name => opts)
        define_method("#{name}_tag") { tag_opts[name] }
      end
      def firsttag
        tagged.first&.tagname
      end
    end
    def tagname = "t#{note}"
    def tagopts = self.class.tag_opts.keys
    def tagc = tagcount + 1
    def tagt = tagtmp.to_s + tagname_upcase
    def tagf = self.class.firsttag
    private
    def tagit
      self.note ||= tagname
      errors.add(:note, :blank) if note.blank?
      throw :abort if note == "z"
    end
  end
R
w "app/models/k_order.rb", <<~'R'
  class KOrder < ApplicationRecord
    self.table_name = "orders"
    include KTagged
    tagwith :a, b: 1
    def x = tagname + tagtmp.to_s
    def y = a_tag
    def z = self.class.tagged2.map(&:tagname)
  end
R
w "app/controllers/concerns/k_authed.rb", <<~'R'
  module KAuthed
    extend ActiveSupport::Concern
    included do
      before_action :need, unless: -> { request.get? || params[:open] }
      before_action { @start = Time.current }
      after_action -> { response.headers["X"] = took.to_s }
      around_action :timed
      helper_method :cur, :cur?
      rescue_from ActiveRecord::RecordNotFound, with: :gone
      rescue_from(KeyError) { |e| render plain: e.message, status: :bad_request }
      etag { cur&.id }
      layout :pick
    end
    class_methods do
      def allow_all(**o) = skip_before_action(:need, **o)
      def only_admin(**o)
        before_action(**o) { redirect_to(root_path2) unless cur? }
      end
    end
    def root_path2 = "/"
    private
    def cur = @cur ||= Order.find_by(id: session[:oid]) || from_cookie
    def cur? = cur.present?
    def from_cookie = cookies.signed[:o].then { |i| Order.find_by(id: i) if i }
    def need = cur? || deny
    def deny
      session[:back] = request.url
      respond_to do |f|
        f.html { redirect_to root_path2, alert: "no" }
        f.json { head :unauthorized }
        f.any { head :forbidden }
      end
    end
    def gone(e) = render(plain: e.message, status: :not_found)
    def timed
      t = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      yield
    ensure
      logger.info { "took #{Process.clock_gettime(Process::CLOCK_MONOTONIC) - t}" }
    end
    def took = Time.current - @start
    def pick = request.xhr? ? false : "application"
  end
R
w "app/controllers/k_orders_controller.rb", <<~'R'
  class KOrdersController < ActionController::Base
    include KAuthed
    allow_all only: :index
    only_admin only: :destroy
    protect_from_forgery with: :exception, prepend: true, unless: -> { request.format.json? }
    rate_limit to: 10, within: 3.minutes, only: :create, by: -> { request.domain }, with: -> { redirect_to "/", alert: "x" } if respond_to?(:rate_limit)
    before_action :set, only: %i[show update destroy]
    before_action only: :show do
      fresh_when(@order)
    end
    http_basic_authenticate_with name: "a", password: "b", only: :destroy
    helper_method def title = "t"
    helper { def short(o) = truncate(o.note.to_s, length: 5) }
    add_flash_types :warn
    content_security_policy(only: :index) { |p| p.script_src :self }
    self.per = 5 if respond_to?(:per=)
    Row = Struct.new(:a, :b) { def sum = a.to_i + b.to_i }
    PERMIT = %i[note total].freeze
    def index
      @orders = Order.order(created_at: :desc)
      @orders = @orders.where(note: params[:q]) if params[:q].present?
      @page = [params[:page].to_i, 1].max
      @orders = @orders.offset((@page - 1) * 10).limit(10).includes(:customer)
      respond_to do |format|
        format.html
        format.json { render json: @orders.as_json(only: %i[id note]) }
        format.csv { send_data @orders.map { |o| [o.id, o.note].join(",") }.join("\n"), filename: "o.csv" }
        format.turbo_stream if false
      end
    end
    def show = respond_to { |f| f.html; f.json { render json: @order } }
    def create
      @order = Order.new(ord)
      if @order.save
        flash[:warn] = "w"
        redirect_to @order, notice: "ok", status: :see_other
      else
        flash.now[:alert] = @order.errors.full_messages.to_sentence
        render :new, status: :unprocessable_entity
      end
    end
    def update
      if @order.update(ord.merge(note: "z")) then redirect_back fallback_location: "/", warn: "x"
      else render :edit
      end
    end
    def destroy
      @order.destroy!
      cookies.permanent[:gone] = { value: "1", httponly: true }
      cookies.delete(:o)
      reset_session
      head :no_content
    end
    def stream
      self.response_body = Enumerator.new { |y| y << "a" }
      response.headers["Content-Type"] = "text/plain"
      request.headers["X-A"].to_s
      request.remote_ip + request.user_agent.to_s
    end
    def rows = render(json: [Row.new(1, 2).sum, Row.new(a: 1).to_h, view_context.number_to_currency(3), helpers.short(Order.new)])
    def up
      f = params.require(:file)
      return head(:bad_request) unless f.respond_to?(:read)
      send_file f.path, type: f.content_type, disposition: :inline
    end
    private
    def set = @order = Order.find(params[:id])
    def ord = params.require(:order).permit(*PERMIT, tags: [], meta: {}).compact_blank
    def default_url_options = { locale: I18n.locale }.merge(super)
  end
R
w "app/mailers/k_mailer.rb", <<~'R'
  class KMailer < ActionMailer::Base
    default from: -> { "a@#{host}" }, "X-A": ->(m) { m.host2 }
    default to: -> { Order.pluck(:note) }, reply_to: :rep
    layout "mailer", only: :hi
    before_action { @o = params[:order] }
    before_action :pick, if: -> { params[:x] }
    before_deliver :chk if respond_to?(:before_deliver)
    after_deliver { @o.touch }
    around_deliver ->(m, b) { b.call } if false
    rescue_from(StandardError) { |e| logger.error(e.message) }
    helper_method :host
    def hi
      attachments["a.txt"] = "x"
      attachments.inline["b.png"] = { mime_type: "image/png", content: "x" }
      headers["X-B"] = "1"
      headers "X-C" => "2"
      mail(to: @o.note, subject: default_i18n_subject(a: 1), bcc: %w[a b]) do |f|
        f.html { render layout: "x" }
        f.text { render plain: "hi #{host}" }
      end
    end
    def host2 = "h"
    private
    def host = "x.y"
    def rep = "r"
    def pick = @p = email_address_with_name("a@b.c", "A")
    def chk = throw(:abort) if false
  end
R
w "app/jobs/k_job.rb", <<~'R'
  class KJob < ApplicationJob
    queue_as { arguments.first ? :low : :high }
    queue_with_priority { prio }
    retry_on(StandardError, wait: ->(n) { n * 2 }, attempts: 3) { |job, e| job.logger.error(e.message); job.fail_with(e) }
    retry_on Timeout::Error, wait: :polynomially_longer, attempts: :unlimited
    discard_on(ActiveJob::DeserializationError) { |job, error| Rails.logger.warn(job.job_id + error.message) }
    rescue_from(KeyError) { |e| retry_job wait: 5.minutes, queue: :low if executions < 3 }
    before_enqueue { throw :abort if arguments.empty? }
    around_perform { |job, block| job.prio; block.call }
    around_perform :lock
    after_perform { |job| job.done }
    after_discard { |job, e| job.fail_with(e) } if respond_to?(:after_discard)
    def perform(order, at: Time.current)
      order.touch
      self.class.set(wait_until: at + 1.hour, priority: 1).perform_later(order)
      ActiveJob.perform_all_later(self.class.new(order))
      Order.where(id: order.id).find_each { KJob.perform_later(_1) }
    end
    def prio = 1
    def done = logger.tagged("x") { logger.info("d") }
    def fail_with(e) = e.full_message
    private def lock = yield
  end
R
w "app/helpers/k_helper.rb", <<~'R'
  module KHelper
    def k_link(o, **opts, &) = link_to(order_path(o), **opts, class: class_names("a", b: o.note), &)
    def k_list(os) = content_tag(:ul) { os.each { |o| concat(tag.li(o.note, data: { id: o.id })) } }
    def k_safe(os) = safe_join(os.map { |o| tag.b(o.note) }, ", ".html_safe)
    def k_time(t) = tag.time(time_ago_in_words(t), datetime: t.iso8601)
    def k_cap = capture { concat "a" }
    def k_cf = content_for(:x) { "a" }
    def k_cf2 = content_for?(:x) ? content_for(:x) : nil
    def k_form(o) = form_with(model: o) { |f| f.label(:note) + f.text_field(:note) + f.submit }
    def k_render(o) = render("orders/row", o:) + render(partial: "a", collection: [1], as: :b)
    def k_cur = current_page?("/") && controller_name == "x" && params[:a] && request.path && flash[:a]
    def k_ic(n) = raw(File.read(Rails.root.join("app/assets", "#{n}.svg")))
    def k_cache(o) = cache(o) { "x" }
    def k_num(n) = number_with_delimiter(n) + number_to_human_size(n) + pluralize(n, "x")
    def k_t = t(".a", default: "b") + l(Date.current, format: :short)
    def k_opts = options_for_select([["a", 1]], 1) + options_from_collection_for_select(Order.all, :id, :note)
    def k_img = image_tag("a.png", alt: "") + (asset_path("x") + url_for(controller: "a", action: "b"))
    def k_cyc = cycle("a", "b")
    def k_b(&block) = tag.div(capture(&block), class: "x")
    def k_tr = truncate(strip_tags("a"), length: 3) + simple_format("x") + sanitize("a", tags: %w[b])
    def k_btn(o) = button_to("x", order_path(o), method: :delete, form: { data: { a: 1 } })
  end
R
w "app/services/k_core.rb", <<~'R'
  class KCore
    include ActiveModel::Model
    include ActiveModel::Attributes
    include ActiveModel::Validations::Callbacks
    extend ActiveModel::Callbacks
    extend Forwardable
    include Enumerable
    define_model_callbacks :save
    before_validation { self.name = name.to_s.strip }
    before_save { nm }
    attribute :name, :string
    attribute :n, :integer, default: -> { 3 }
    validates :name, presence: { message: "x" }, if: -> { nm }
    validate :chk
    def_delegators :list, :size, :empty?, :<<
    def_delegator :list, :first, :head
    Error = Class.new(StandardError)
    class Bad < StandardError
      attr_reader :code
      def initialize(msg = "bad", code: 1) = (super(msg); @code = code)
    end
    Pt = Data.define(:x, :y) do
      def self.zero = new(x: 0, y: 0)
      def +(o) = with(x: x + o.x, y: y + o.y)
    end
    KINDS = { a: ->(x) { x + 1 }, b: :to_s.to_proc }.freeze
    class << self
      attr_accessor :config
      def configure = yield(self.config ||= {})
      def call(...) = new(...).call
      def inst = @inst ||= new
      delegate :size, to: :inst
    end
    private_class_method def self.hid = 1
    def each(&block)
      return enum_for(:each) { 3 } unless block
      list.each(&block)
    end
    def list = @list ||= []
    def nm = name.presence
    def chk = errors.add(:base, "no") unless false
    def call
      run_callbacks(:save) { true }
      map { |x| x }.first(2)
      x = Pt.zero + Pt.new(1, 2)
      case x
      in { x: Integer => a, y: } if a > y then a
      in Pt(x:, y:) then x + y
      end
      raise Bad.new(code: 4) if n.to_i > 5
      raise Error, "e" unless n
      KINDS[:a].call(1) + KINDS.fetch(:a).(2)
    rescue Bad => e
      e.code
    rescue Error, KeyError => e
      warn e.message, uplevel: 1
      e.backtrace&.first
    else 1
    ensure self.class.config&.clear
    end
    def http
      uri = URI.parse("http://a/b")
      Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") do |h|
        r = h.request(Net::HTTP::Get.new(uri))
        r.is_a?(Net::HTTPSuccess) ? JSON.parse(r.body, symbolize_names: true) : r.code.to_i
      end
    end
    def csv = CSV.generate { |c| c << %w[a b]; list.each { |r| c << [r] } }
    def memo = Rails.cache.fetch(["a", n], expires_in: 1.hour) { Order.count }
    def inst = ActiveSupport::Notifications.instrument("a.b", x: 1) { |p| p[:y] = 2 }
    def tz = Time.zone.parse("2020-01-01").beginning_of_day.then { _1..(_1 + 1.day) }
    def hsh = list.group_by(&:class).transform_values(&:size).max_by { |_, v| v }&.first
    def h2 = list.each_with_object(Hash.new { |h, k| h[k] = [] }) { |x, h| h[x] << 1 }.sum { |_, v| v.size }
    def zipd = list.zip([1]).each_with_index.map { |(a, b), i| [a, b.to_i + i] }.to_h { |a, b| [a, b] }
    def strs = "a-b".split("-", 2).then { |a, b| "#{a}#{b}" }.tr("a", "b").gsub(/(b)/) { $1.upcase }.scan(/\w/).tally
    def lz = (1..).lazy.map { _1 * 2 }.select(&:even?).first(3).inject(:+)
    def tmp = Tempfile.create("x") { |f| f.write("a"); f.rewind; f.read }
    def thr = [1].map { |i| Thread.new { i } }.map(&:value).sum
    def kw(a, b = 1, *c, d:, e: 2, **f, &g) = [a, b, c, d, e, f, g]
    def kw2 = kw(1, d: 1, z: 2) { 1 }
    def cfg = Rails.application.config_for(:x)[:a] || Rails.configuration.x.foo || Rails.application.credentials.dig(:a, :b)
    def env = ENV.fetch("A") { "b" } + ENV["B"].to_s
    def cat = catch(:done) { throw :done, 3 }
    def frz = %w[a].each_slice(2).to_a.flatten.freeze.sample(random: Random.new(1))
    def dt = Date.current.all_month.each_cons(2).map { |a, b| (b - a).to_i }
    def meth = method(:kw).unbind.bind(self).call(1, d: 2)
    def bl = %i[name n].index_with { public_send(_1) }
    def sg = singleton_class.include?(Enumerable) && self.class.instance_methods(false).any?
  end
R
w "app/models/k_current.rb", <<~'R'
  class KCurrent < ActiveSupport::CurrentAttributes
    attribute :order, :rid
    attribute :zone, default: "UTC"
    delegate :note, to: :order, allow_nil: true, prefix: true
    resets { Time.zone = nil }
    before_reset { rid }
    def order=(o)
      super
      self.rid = o&.id
    end
    def self.go = set(order: Order.first) { order_note }
  end
R
