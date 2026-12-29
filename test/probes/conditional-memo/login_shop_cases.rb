# frozen_string_literal: true

# The login that most Rails apps write: the record of the session, kept in
# an instance variable, where the session holds an id. It gives nil where the
# session holds none, where the row is gone, and after a logout.
# [name, nil, run-time value, target]
CUSTOMER = "Instance[%w[Customer ApplicationRecord ActiveRecord::Base Object]]"
ORDER = "Instance[%w[Order ApplicationRecord ActiveRecord::Base Object]]"
FIND = "Customer.find_by(id: session[:customer_id])"
FORMS = {
  "modifier, no session" => ["def current_customer\n    @current_customer ||= #{FIND} if session[:customer_id]\n  end", "nil"],
  "modifier, a session" => ["def current_customer\n    @current_customer ||= #{FIND} if session[:customer_id]\n  end", CUSTOMER],
  "a block if with find" => ["def current_customer\n    if session[:customer_id]\n      @current_customer ||= Customer.find(session[:customer_id])\n    end\n  end", "nil"],
  "a return ahead" => ["def current_customer\n    return unless session[:customer_id]\n\n    @current_customer ||= #{FIND}\n  end", "nil"],
  "an elsif with a cookie and a login" => ["def current_customer\n    if (id = session[:customer_id])\n      @current_customer ||= Customer.find_by(id: id)\n    elsif (id = cookies.signed[:customer_id])\n      customer = Customer.find_by(id: id)\n      @current_customer = customer\n    end\n  end", "nil"],
  "a logout writes nil" => ["def current_customer\n    @current_customer ||= Customer.find(session[:customer_id]) if session[:customer_id]\n  end\n\n  def log_out\n    reset_session\n    @current_customer = nil\n  end", "nil"],
  "another record in the variable" => ["def current_customer\n    @current_customer ||= #{FIND} if session[:customer_id]\n  end\n\n  def stand_in\n    @current_customer = Order.first\n  end", ORDER],
  "a guest where no session is" => ["def current_customer\n    if session[:customer_id]\n      @current_customer ||= #{FIND}\n    else\n      Order.new\n    end\n  end", ORDER],
  "written by its name" => ["def current_customer\n    @current_customer ||= #{FIND} if session[:customer_id]\n  end\n\n  def stand_in\n    instance_variable_set(\"@current_\#{params[:kind]}\", Order.first)\n  end", ORDER],
  "a helper that both take" => ["helper_method :current_customer\n\n  def current_customer\n    @current_customer ||= #{FIND} if session[:customer_id]\n  end", "nil"]
}.freeze
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n#{FORMS.size.times.map { "  get \"login#{_1}\", to: \"login#{_1}#show\"\n" }.join}end\n",
    **FORMS.values.each_with_index.to_h do |(body, _), at|
      ["app/controllers/login#{at}_controller.rb", "class Login#{at}Controller < ActionController::Base\n  def show = head(:ok)\n\n  private\n\n  #{body}\nend\n"]
    end
  },
  "insert" => [
    ["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]
  ]
}.freeze
CASES = FORMS.each_with_index.map { |(name, (_, value)), at| [name, nil, value, "Login#{at}Controller#current_customer"] }.freeze
