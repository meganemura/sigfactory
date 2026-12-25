# frozen_string_literal: true

# The table of Oracle, written by hand from the documentation of each library.
class Oracle
  ANY = /\A/
  # A class with its methods: rows of the table where a signature declares the
  # class already, else a declaration of its own.
  def self.klass(arm, name, methods, above: "::Object")
    methods.each { |names, type| type(arm, /\A#{Regexp.escape(name)}\z/, names, type) }
    rows = methods.flat_map { |names, type| names.split.map { "  def #{_1}: #{type.start_with?("(", "[") && type.include?("->") ? type : "(*untyped, **untyped) ?{ (?) -> untyped } -> #{type}"}\n" } }
    declare(arm, name, "class ::#{name} < #{above}\n#{rows.join}end\n")
  end

  # --- Rails: macros of a class body, whose value nobody reads
  type "rails", /\A(?:Active|Action|Abstract|Rails|Module|Class)/, %w[
    has_many has_one belongs_to has_and_belongs_to_many has_one_attached has_many_attached has_rich_text has_secure_password has_secure_token
    validates validate validates_length_of validates_uniqueness_of validates_presence_of validates_format_of validates_each scope default_scope enum
    before_action after_action around_action skip_before_action skip_after_action before_save after_save before_create after_create before_update
    after_update before_destroy after_destroy after_commit after_create_commit after_update_commit after_destroy_commit after_save_commit after_rollback
    before_validation after_validation after_initialize after_find after_touch around_perform before_perform after_perform rescue_from queue_as layout helper helper_method
    default delegate alias_attribute attribute retry_on discard_on protect_from_forgery rate_limit allow_browser etag
    accepts_nested_attributes_for serialize identified_by
  ].join(" "), "nil"

  # --- Action Pack
  type "rails", /\A(?:ActionController|AbstractController|ActionView::|ActionMailer)/, "render render_to_string", "::String"
  type "rails", /\AActionController/, "redirect_to redirect_back redirect_back_or_to", "::Integer"
  type "rails", /\AActionController/, "respond_to", "::String"
  type "rails", /\AActionController/, "head fresh_when stale?", "bool"
  type "rails", /\AActionController/, "send_data send_file", "::String"
  type "rails", /\AActionController|\AActionView::Helpers::ControllerHelper/, "request", "::ActionDispatch::Request"
  type "rails", /\AActionController|\AActionView::Helpers::ControllerHelper/, "response", "::ActionDispatch::Response"
  type "rails", /\AActionController|\AActionView::Helpers::ControllerHelper/, "params", "::ActionController::Parameters"
  type "rails", /\AActionController|\AActionDispatch::Request\z|\AActionView::Helpers::ControllerHelper/, "session", "::ActionDispatch::Request::Session"
  type "rails", /\AActionController|\AActionView::Helpers::ControllerHelper|\AActionDispatch::Flash/, "flash", "::ActionDispatch::Flash::FlashHash"
  type "rails", /\AActionController|\AActionDispatch|\AActionView::Helpers::ControllerHelper/, "cookies cookie_jar", "::ActionDispatch::Cookies::CookieJar"
  type "rails", /\AActionController|\AActionView::Helpers::ControllerHelper/, "controller_name action_name controller_path form_authenticity_token", "::String"
  type "rails", /\AActionController/, "authenticate_with_http_token authenticate_or_request_with_http_token authenticate_with_http_basic", "[T] (*untyped) { (::String, untyped) -> T } -> T?"
  type "rails", /\AActionController::Parameters\z/, "permit slice except merge", "::ActionController::Parameters"
  type "rails", /\AActionController::Parameters\z/, "to_h to_unsafe_h", "::Hash[::String, untyped]"
  type "rails", /\AActionController::Parameters\z/, "key? has_key? include? empty? permitted? any? present?", "bool"
  type "rails", /\AActionController::Parameters\z/, "keys", "::Array[::String]"
  type "rails", /\AAbstractController::Collector/, "json html rss turbo_stream text js xml any svg png css md zip", "nil"
  type "rails", /\A(?:ActionDispatch::(?:Request|Http)|Rack::Request)/, "fullpath original_fullpath original_url url path host host_with_port protocol base_url request_method method raw_post path_info script_name query_string scheme remote_ip ip request_id server_software", "::String"
  type "rails", /\A(?:ActionDispatch::(?:Request|Http)|Rack::Request)/, "referer referrer user_agent authorization content_type media_type subdomain", "::String?"
  type "rails", /\A(?:ActionDispatch::(?:Request|Http)|Rack::Request)/, "xhr? get? post? put? patch? delete? head? ssl? local? form_data?", "bool"
  type "rails", /\A(?:ActionDispatch::(?:Request|Http)|Rack::Request)/, "port content_length", "::Integer"
  type "rails", /\A(?:ActionDispatch::(?:Request|Http)|Rack::Request)/, "format", "::Mime::Type"
  type "rails", /\A(?:ActionDispatch::(?:Request|Http)|Rack::Request)/, "body", "::StringIO"
  type "rails", /\A(?:ActionDispatch::(?:Request|Http)|Rack::Request)/, "headers", "::ActionDispatch::Http::Headers"
  type "rails", /\A(?:ActionDispatch::(?:Request|Http)|Rack::Request)/, "env", "::Hash[::String, untyped]"
  type "rails", /\A(?:ActionDispatch::(?:Request|Http)|Rack::Request)/, "query_parameters request_parameters path_parameters parameters", "::Hash[::String, untyped]"
  type "rails", /\AActionDispatch::Flash::FlashHash\z/, "[]", "::String?"
  type "rails", /\AActionDispatch::Flash::FlashHash\z/, "empty? any? key?", "bool"
  type "rails", /\AActionDispatch::Flash::FlashHash\z/, "now", "::ActionDispatch::Flash::FlashNow"
  type "rails", /\AActionDispatch::Flash|\AActionDispatch::Request::Session|\AActionDispatch::Cookies/, "[]=", "(::String | ::Hash[untyped, untyped] | nil)"
  type "rails", /\AActionDispatch::Request::Session\z/, "keys", "::Array[::String]"
  type "rails", /\AActionDispatch::Request::Session\z/, "id", "::Rack::Session::SessionId?"
  type "rails", /\AActionDispatch::Cookies/, "[] delete", "::String?"
  type "rails", /\AActionDispatch::Cookies/, "signed encrypted permanent signed_or_encrypted build", "::ActionDispatch::Cookies::CookieJar"
  type "rails", /\AActionDispatch::Routing::RouteSet/, "recognize_path", "::Hash[::Symbol, ::String]"
  klass "rails", "ActionDispatch::Http::Headers", { "[] fetch" => "untyped", "key? include?" => "bool", "[]=" => "(::String, untyped) -> untyped" }
  klass "rails", "ActionDispatch::Response", { "body content_type" => "::String", "status" => "::Integer", "headers" => "::Hash[::String, ::String]", "body= status= content_type=" => "(untyped) -> untyped" }
  klass "rails", "Mime::Type", { "to_s to_str" => "::String", "symbol ref to_sym" => "::Symbol", "html? json? rss? turbo_stream? ==" => "(*untyped) -> bool" }

  # --- Action View
  type "rails", /\AActionView::Helpers/, "tag content_tag link_to link_to_if link_to_unless link_to_unless_current button_to image_tag javascript_tag stylesheet_link_tag javascript_include_tag form_tag form_with form_for hidden_field_tag submit_tag button_tag label_tag text_field_tag check_box_tag radio_button_tag select_tag text_area_tag simple_format safe_join content_for provide raw concat capture cdata_section video_tag audio_tag favicon_link_tag auto_discovery_link_tag csrf_meta_tags csp_meta_tag options_for_select options_from_collection_for_select time_tag mail_to lexxy_prompt house_md house_md_toolbar input div span", "::ActiveSupport::SafeBuffer"
  type "rails", /\AActionView::Helpers|\ARails::HTML/, "sanitize highlight", "::ActiveSupport::SafeBuffer"
  type "rails", /\AActionView::Helpers/, "number_with_delimiter number_to_human number_to_human_size number_to_percentage number_to_currency number_with_precision time_ago_in_words distance_of_time_in_words distance_of_time_in_words_to_now pluralize truncate excerpt strip_tags strip_links word_wrap cycle image_path asset_path image_url asset_url url_for dom_id dom_class translate t localize l", "::String"
  type "rails", /\AActiveSupport::NumberHelper/, "number_with_delimiter number_to_human number_to_human_size number_to_percentage number_to_currency number_with_precision number_to_delimited number_to_rounded", "::String"
  type "rails", /\AActionView::Helpers/, "content_for? current_page? cache", "bool"
  type "rails", /\AActionView::RecordIdentifier|\AActionView::Helpers/, "dom_id dom_class", "::String"

  # --- Active Record
  ADAPTER = "::ActiveRecord::ConnectionAdapters::AbstractAdapter"
  type "rails", /\AActiveRecord::(?:ConnectionHandling|Relation|Base|Core|Migrat)/, "connection lease_connection retrieve_connection", ADAPTER
  type "rails", /\AActiveRecord::ConnectionHandling/, "with_connection", "[T] (**untyped) { (#{ADAPTER}) -> T } -> T"
  type "rails", /\AActiveRecord::ConnectionHandling/, "connection_pool", "::ActiveRecord::ConnectionAdapters::ConnectionPool"
  type "rails", /\AActiveRecord::ConnectionHandling/, "clear_query_caches_for_current_thread establish_connection connects_to connected_to", "nil"
  ROW = "::Hash[::String, untyped]"
  klass "rails", "ActiveRecord::ConnectionAdapters::AbstractAdapter", {
    "execute" => "untyped", "exec_query select_all exec_insert_all" => "::ActiveRecord::Result", "select_rows" => "::Array[::Array[untyped]]", "select_values" => "::Array[untyped]", "select_one" => "#{ROW}?",
    "select_value" => "untyped", "quote quote_string quote_column_name quote_table_name adapter_name" => "::String", "update insert delete exec_delete exec_update" => "::Integer",
    "transaction_open? active? table_exists? index_exists? column_exists? supports_insert_returning?" => "bool", "tables" => "::Array[::String]", "transaction" => "[T] (**untyped) { (?) -> T } -> T", "disconnect! reconnect! verify!" => "nil",
    "raw_connection pool columns database_version" => "untyped"
  }
  klass "rails", "ActiveRecord::ConnectionAdapters::ConnectionPool", { "with_connection" => "[T] (**untyped) { (#{ADAPTER}) -> T } -> T", "disconnect! release_connection" => "nil", "db_config" => "untyped", "size" => "::Integer" }
  klass "rails", "ActiveRecord::Result", { "first" => "() -> #{ROW}? | (::Integer) -> ::Array[#{ROW}]", "last" => "() -> #{ROW}?", "rows" => "::Array[::Array[untyped]]", "to_a to_ary" => "() -> ::Array[#{ROW}]", "columns" => "::Array[::String]",
                                           "each" => "() { (#{ROW}) -> untyped } -> self | () -> ::Enumerator[#{ROW}, untyped]", "map" => "[T] () { (#{ROW}) -> T } -> ::Array[T]", "length size count" => "::Integer", "empty? any?" => "bool",
                                           "pluck cast_values" => "::Array[untyped]", "index_by" => "[T] () { (#{ROW}) -> T } -> ::Hash[T, #{ROW}]", "group_by" => "[T] () { (#{ROW}) -> T } -> ::Hash[T, ::Array[#{ROW}]]" }
  RELATIONS = /::ActiveRecord_(?:Relation|AssociationRelation|Associations_CollectionProxy)\z/
  type "rails", RELATIONS, "select group reselect distinct extending from joins left_outer_joins includes preload eager_load references unscope reorder rewhere none lock readonly merge in_order_of", "::%{model}::ActiveRecord_Relation"
  type "rails", RELATIONS, "pluck ids", "::Array[untyped]"
  type "rails", RELATIONS, "any? none? empty? exists? many? one? blank? present? include?", "bool"
  type "rails", RELATIONS, "delete_all update_all destroy_by delete_by", "::Integer"
  type "rails", /\AActiveRecord::Relation\z/, "blank? present? any? none? empty? exists?", "bool"
  type "rails", /\AActiveRecord::(?:Relation|Querying)\z/, "update_all delete_all", "::Integer"
  type "rails", /\AActiveRecord::Relation\z/, "to_sql", "::String"
  type "rails", /\AActiveRecord::Relation\z/, "klass model", "singleton(::ActiveRecord::Base)"
  type "rails", /\AActiveRecord::/, "find_by_sql", "::Array[instance]"
  type "rails", /\AActiveRecord::/, "upsert upsert_all insert insert_all insert! insert_all! exec_query select_all", "::ActiveRecord::Result"
  type "rails", /\AActiveRecord::/, "update_attribute new_record? persisted? destroyed? changed? has_changes_to_save? saved_changes? will_save_change_to_attribute? saved_change_to_attribute? previously_new_record? readonly? has_attribute? attribute_present? marked_for_destruction? save save! update update! update_columns update_column touch valid? validate validate! invalid? no_touching? ==", "bool"
  type "rails", /\AActiveRecord::|\AActiveModel::/, "attributes changes saved_changes previous_changes changes_to_save attributes_before_type_cast serializable_hash as_json", "::Hash[::String, untyped]"
  type "rails", /\AActiveRecord::|\AActiveModel::/, "attribute_names column_names changed", "::Array[::String]"
  type "rails", /\AActiveRecord::|\AActiveModel::/, "clear_attribute_changes clear_changes_information clear_association_cache reset_counters", "nil"
  type "rails", /\AActiveRecord::/, "signed_id cache_key cache_key_with_version cache_version to_param to_gid_param table_name quoted_table_name", "::String"
  type "rails", /\AActiveRecord::/, "association", "::ActiveRecord::Associations::Association"
  type "rails", /\AActiveRecord::/, "increment! decrement! increment decrement toggle toggle! destroy destroy! reload becomes lock! dup", "self"
  type "rails", /\AActiveRecord::/, "update_counters increment_counter decrement_counter count delete_by", "::Integer"
  type "rails", /\AActiveRecord::Locking::Pessimistic/, "with_lock", "[T] (*untyped, **untyped) { () -> T } -> T"
  type "rails", /\AActiveRecord::/, "transaction uncached no_touching unscoped suppress", "[T] (*untyped, **untyped) { (?) -> T } -> T"
  type "rails", /\AActiveRecord::RecordInvalid|\AActiveRecord::Record/, "record", "::ActiveRecord::Base"
  type "rails", /\AActiveRecord::QueryMethods\z/, "all", "self"
  type "rails", /\AArel\z/, "sql", "::Arel::Nodes::SqlLiteral"
  klass "rails", "ActiveRecord::Associations::Association", { "loaded?" => "bool", "target reset reload" => "untyped", "target=" => "(untyped) -> untyped" }
  klass "rails", "Arel::Nodes::SqlLiteral", {}, above: "::String"
  type "rails", /\AActiveModel::Name/, "singular plural param_key route_key singular_route_key element human collection i18n_key to_s", "::String"
  type "rails", /\AActiveModel::|\AActiveRecord::/, "model_name", "::ActiveModel::Name"
  type "rails", /\AActiveModel::Errors/, "full_messages", "::Array[::String]"

  type "rails", /\ASigfactory::ApplicationRoutes/, "url_helpers", "::Module"

  # --- Active Support and Railties
  type "rails", ANY, "blank? present? in? starts_with? ends_with? exclude? include_hash? many? acts_like?", "bool"
  type "rails", /\AString\z/, "pluralize singularize camelize classify underscore dasherize titleize humanize parameterize truncate squish demodulize tableize upcase_first downcase_first remove strip_heredoc first last from to at truncate_words truncate_bytes foreign_key", "::String"
  type "rails", /\AString\z/, "constantize", "::Module"
  type "rails", /\AString\z/, "safe_constantize", "::Module?"
  type "rails", /\AString\z/, "html_safe", "::ActiveSupport::SafeBuffer"
  type "rails", /\AString\z/, "inquiry", "::ActiveSupport::StringInquirer"
  type "rails", /\ANilClass\z/, "try", "nil"
  type "rails", /\A(?:Object|String|Array|Hash|Integer|NilClass)\z/, "to_json to_param to_query", "::String"
  type "rails", /\A(?:Integer|Numeric)\z/, "kilobytes megabytes gigabytes bytes kilobyte megabyte gigabyte", "::Integer"
  type "rails", /\A(?:Integer|Numeric)\z/, "seconds minutes hours days weeks months years second minute hour day week month year fortnights", "::ActiveSupport::Duration"
  type "rails", /\A(?:ActiveSupport::Duration|Time|DateTime|Date|ActiveSupport::TimeWithZone)\z/, "ago since from_now until beginning_of_day end_of_day midnight change advance in_time_zone utc yesterday tomorrow beginning_of_week end_of_week beginning_of_month end_of_month beginning_of_hour round floor", "::ActiveSupport::TimeWithZone"
  type "rails", /\AActiveSupport::TimeWithZone\z/, "strftime iso8601 to_fs httpdate rfc2822 to_s inspect zone", "::String"
  type "rails", /\AActiveSupport::TimeWithZone\z/, "-", "(::Time | ::ActiveSupport::TimeWithZone) -> ::Float | (untyped) -> ::ActiveSupport::TimeWithZone"
  type "rails", /\AActiveSupport::SecurityUtils/, "secure_compare fixed_length_secure_compare", "bool"
  type "rails", /\AActiveSupport::Message/, "generate encrypt_and_sign", "::String"
  type "rails", /\AActiveSupport::CurrentAttributes/, "set", "[T] (*untyped, **untyped) { () -> T } -> T"
  type "rails", /\AActiveSupport::Testing::FileFixtures/, "file_fixture", "::Pathname"
  type "rails", /\ARails\z/, "cache", "::ActiveSupport::Cache::Store"
  type "rails", /\A(?:Rails|ActiveJob::Base|ActionController|ActiveRecord|ActionCable|AbstractController|ActionMailer)/, "logger", "::ActiveSupport::Logger"
  type "rails", /\ARails\z/, "env", "::ActiveSupport::StringInquirer"
  type "rails", /\ARails\z/, "root public_path", "::Pathname"
  type "rails", /\A(?:Rails|AbstractController|ActionController)/, "perform_caching allow_forgery_protection", "bool"
  type "rails", /\AActionController::Helpers::ClassMethods/, "helpers", "::ActionView::Base"
  klass "rails", "ActiveSupport::Cache::Store", { "fetch" => "[T] (untyped, **untyped) { (?) -> T } -> T", "read" => "untyped", "exist? write delete" => "bool", "increment decrement" => "::Integer?", "clear delete_matched" => "nil",
                                                  "read_multi fetch_multi" => "::Hash[::String, untyped]" }
  klass "rails", "ActiveSupport::Logger", { "info debug warn error fatal unknown add" => "(*untyped) ?{ () -> untyped } -> bool", "tagged silence" => "[T] (*untyped) { (?) -> T } -> T", "level" => "::Integer", "info? debug?" => "bool", "level= formatter=" => "(untyped) -> untyped" }
  klass "rails", "ActiveSupport::StringInquirer", {}, above: "::String"
  klass "rails", "ActiveSupport::SafeBuffer", { "html_safe?" => "bool", "html_safe concat << + safe_concat" => "::ActiveSupport::SafeBuffer" }, above: "::String"

  # --- Jobs, mail, cable, storage, text
  type "rails", /\AActiveJob::/, "perform_later", "::ActiveJob::Base"
  type "rails", /\AActiveJob::/, "set", "::ActiveJob::ConfiguredJob"
  type "rails", /\AActiveJob\z/, "perform_all_later", "nil"
  klass "rails", "ActiveJob::ConfiguredJob", { "perform_later" => "::ActiveJob::Base", "perform_now" => "untyped" }
  type "rails", /\AActionMailer::MessageDelivery/, "deliver_later", "::ActiveJob::Base"
  type "rails", /\AActionMailer::MessageDelivery/, "deliver_now deliver", "::Mail::Message"
  type "rails", /\AActionMailer::Base/, "mail", "::Mail::Message"
  type "rails", /\AActionMailbox::Base/, "bounced! delivered! failed! bounce_with bounce_now_with", "bool"
  type "rails", /\AActionMailbox::Base/, "mail", "::Mail::Message"
  type "rails", /\AActionCable\z/, "server", "::ActionCable::Server::Base"
  klass "rails", "ActionCable::Server::Base", { "broadcast" => "::Integer?", "restart disconnect" => "nil", "remote_connections pubsub config" => "untyped" }
  type "rails", /\AActionCable::/, "stream_from stream_for stream_or_reject_for reject transmit stop_all_streams close broadcast_to broadcast perform_work", "nil"
  type "rails", /\AActionCable::/, "reject_unauthorized_connection", "bot"
  type "rails", /\AActionCable::/, "broadcasting_for", "::String"
  type "rails", /\AActiveStorage\z/, "paths", "::Hash[::Symbol, ::String]"
  type "rails", /\AActiveStorage::/, "create_and_upload! create_before_direct_upload!", "::ActiveStorage::Blob"
  type "rails", /\AActiveStorage::/, "filename", "::ActiveStorage::Filename"
  type "rails", /\AActiveStorage::/, "content_type key url signed_id checksum download service_name", "::String"
  type "rails", /\AActiveStorage::/, "byte_size", "::Integer"
  type "rails", /\AActiveStorage::/, "attached? image? video? audio? text? previewable? variable? representable? analyzed? processed? persisted?", "bool"
  type "rails", /\AActiveStorage::/, "metadata", "::Hash[::String, untyped]"
  type "rails", /\AActiveStorage::/, "record", "::ActiveRecord::Base"
  type "rails", /\AActiveStorage::/, "image", "::ActiveStorage::Attached::One"
  type "rails", /\AActiveStorage::/, "blob", "::ActiveStorage::Blob"
  type "rails", /\AActiveStorage::/, "open", "[T] (**untyped) { (::Tempfile) -> T } -> T"
  type "rails", /\AActiveStorage::/, "probe", "::Hash[::String, untyped]"
  type "rails", /\AActiveStorage::Attached::Model\z/, "reload", "self"
  klass "rails", "ActiveStorage::Filename", { "to_s base extension sanitized extension_without_delimiter extension_with_delimiter" => "() -> ::String" }
  klass "rails", "ActiveStorage::Attached::One", { "attached? analyzed? image? video? audio? previewable? variable? representable? persisted? present? blank?" => "bool", "content_type key signed_id url" => "::String", "filename" => "::ActiveStorage::Filename", "blob" => "::ActiveStorage::Blob",
                                                   "byte_size" => "::Integer", "attachment" => "::ActiveStorage::Attachment?", "attach analyze purge purge_later detach variant preview representation" => "untyped", "metadata" => "::Hash[::String, untyped]", "download" => "::String",
                                                   "open" => "[T] (**untyped) { (::Tempfile) -> T } -> T" }
  type "rails", /\AActionText::/, "from_attachable from_node from_attachables", "::ActionText::Attachment"
  type "rails", /\AActionText::/, "to_plain_text to_html to_s to_markdown to_trix_html to_rendered_html_with_layout", "::String"

  # --- Rails, what the lists of the four apps still had
  type "rails", /\AActiveSupport::(?:Concern|LazyLoadHooks)/, "class_methods included on_load run_load_hooks prepended", "nil"
  type "rails", /\AActiveRecord|\AActiveModel|\AModule/, "delegated_type normalizes around_create around_save around_update around_destroy mattr_accessor cattr_accessor mattr_reader thread_mattr_accessor class_attribute composed_of store store_accessor generates_token_for after_touch counter_culture", "nil"
  type "rails", /\AActiveRecord|::ActiveRecord_/, "strict_loading_by_default", "bool"
  type "rails", /\AActiveRecord::Querying\z/, "where includes joins left_joins left_outer_joins preload eager_load order limit offset distinct select group having readonly references", "::ActiveRecord::Relation"
  type "rails", /\AActiveRecord|::ActiveRecord_/, "ids", "::Array[::Integer]"
  type "rails", /\AActiveRecord|::ActiveRecord_/, "delete_all sum average", "::Integer"
  type "rails", /::ActiveRecord_/, "minimum maximum pick", "(::Integer | ::Float | ::String | ::Time | nil)"
  type "rails", /\AActiveRecord::Reflection/, "reflect_on_association", "::ActiveRecord::Reflection::AssociationReflection"
  type "rails", /\AActiveRecord::Sanitization|\AActiveRecord/, "sanitize_sql sanitize_sql_array sanitize_sql_for_conditions sanitize_sql_like", "::String"
  type "rails", /\AEnumerable\z|\AArray\z/, "index_by", "[T] () { (untyped) -> T } -> ::Hash[T, untyped]"
  type "rails", /\ASecureRandom/, "base58 base36", "::String"
  type "rails", /\AERB::Util/, "html_escape_once html_escape h json_escape", "::ActiveSupport::SafeBuffer"
  type "rails", /\AActiveSupport::Duration/, "inspect to_s iso8601", "::String"
  type "rails", /\AActiveSupport::Duration/, "to_f", "::Float"
  type "rails", /\AActiveSupport::Duration/, "to_i", "::Integer"
  type "rails", /\AActionController::Parameters\z/, "to_s", "::String"
  type "rails", /\AActionView::Helpers/, "file_field_tag email_field_tag password_field_tag url_field_tag search_field_tag number_field_tag date_field_tag field_set_tag", "::ActiveSupport::SafeBuffer"
  type "rails", /\AActionDispatch|\ARack/, "content_security_policy", "::ActionDispatch::ContentSecurityPolicy?"
  type "rails", /\AActionController|\AActionCable|\AActionDispatch/, "cookies", "::ActionDispatch::Cookies::CookieJar"
  type "rails", /\AActionController|\AActionDispatch/, "reset_session", "nil"
  type "rails", /\ARails::HTML/, "tags= attributes=", "nil"
  type "rails", /\ARails::Application/, "importmap", "::Importmap::Map"
  type "rails", /\ARails::Application::Configuration/, "app_version git_revision", "::String?"
  type "rails", /\AGlobalID/, "locate locate_signed", "::ActiveRecord::Base?"

  type "rails", /::ApplicationRoutes|\A\w+::Application\z/, "routes", "::Sigfactory::ApplicationRoutes"
  type "rails", /\AActionText::Content::Filter/, "fragment", "::ActionText::Fragment"
  type "rails", /\AActionText::Content::Filter/, "apply", "::ActionText::Content"
  type "rails", /\AActionText::Content::Filter/, "applicable?", "bool"
  type "rails", /\AActionText::/, "tag_name", "::String"
  type "rails", /\AActionText::RichText/, "new", "::ActionText::RichText"
  type "rails", /\AActionText::/, "attachable_from_possibly_expired_sgid", "::ActiveRecord::Base?"
  type "rails", /\AActionText::ContentHelper/, "allowed_attributes= allowed_tags=", "nil"
  type "rails", /\ARails::HTML/, "allowed_attributes allowed_tags", "::Set[::String]"
  type "rails", /\AActionView::Helpers/, "auto_link", "::ActiveSupport::SafeBuffer"
  type "rails", /\AActionView::Helpers/, "controller", "::ActionController::Base"
  type "rails", /\AActiveStorage::Blob/, "service", "::ActiveStorage::Service"
  type "rails", /\AActiveStorage::Previewer/, "open_tempfile", "[T] (*untyped) { (::Tempfile) -> T } -> T"
  type "rails", /\AActiveRecord|\AActiveModel/, "valid?", "bool"
  type "rails", /\AActiveRecord::/, "connection_db_config", "::ActiveRecord::DatabaseConfigurations::HashConfig"
  type "rails", /\AActiveRecord::/, "resolve_path", "::String"
  type "rails", /\AActiveRecord::/, "becomes!", "self"
  type "rails", /\AActiveRecord::/, "find_signed find_signed!", "instance"
  type "rails", /\AActiveRecord::/, "current_transaction", "::ActiveRecord::Transaction"
  type "rails", /\AActiveRecord::/, "proxy_association", "::ActiveRecord::Associations::Association"
  type "rails", /\AActionCable::Connection/, "request", "::ActionDispatch::Request"
  type "rails", /\AActionCable::Channel/, "params", "::Hash[::Symbol, untyped]"
  type "rails", /\AActionCable::Channel/, "on_subscribe on_unsubscribe", "nil"
  type "rails", /\AActionController::Metal/, "response_body=", "::String"
  type "rails", /\AActionController|\AAbstractController|\AActionMailer/, "performed? perform_deliveries", "bool"
  type "rails", /\AAbstractController/, "combined_fragment_cache_key", "::Array[untyped]"
  type "rails", /\AAbstractController/, "controller_path", "::String"
  type "rails", /\AAbstractController::Base/, "config", "::ActiveSupport::InheritableOptions"
  type "rails", /\ADateAndTime|\AActiveSupport::(?:EnvironmentInquirer|TimeWithZone)/, "before? after? past? future? today? test? development? production? local?", "bool"
  type "rails", /\AMime::Type/, "lookup lookup_by_extension", "::Mime::Type?"
  type "rails", /\ANumeric\z/, "terabyte terabytes", "::Integer"
  type "rails", /\ARails::Application::Configuration/, "content_security_policy_nonce_generator", "::Proc?"
  type "rails", /\ARails\z/, "autoloaders", "::Rails::Autoloaders"
  type "rails", /\AActiveModel/, "has_json", "nil"
  type "rails", /\AGlobalID/, "find", "::ActiveRecord::Base?"

  type "rails", /::ApplicationObject|\ARails::Application\z|\A\w+::Application\z/, "credentials", "::ActiveSupport::EncryptedConfiguration"
  type "rails", /::ApplicationObject/, "name domain root_url shortname", "::String"
  type "rails", /::ApplicationObject/, "open_signups? read_only? allow_invitation_requests? allow_new_users_to_invite?", "bool"
  type "rails", /\AActiveRecord::Core/, "arel_table", "::Arel::Table"
  type "rails", /\AActiveRecord::/, "arel", "::Arel::SelectManager"
  type "rails", /\AActiveRecord::(?:SpawnMethods|QueryMethods)/, "merge! joins! order! where! offset! limit! select! from from!", "self"
  type "rails", /\AActiveRecord::Querying/, "from", "::ActiveRecord::Relation"
  type "rails", /\AActiveRecord::/, "record_timestamps=", "bool"
  type "rails", /\AActiveRecord::/, "primary_key=", "::String"
  type "rails", /\AArel::Table/, "[]", "::Arel::Attributes::Attribute"
  type "rails", /\AArel\z/, "star", "::Arel::Nodes::SqlLiteral"
  type "rails", /\AActionDispatch::Integration::Session/, "response", "::ActionDispatch::Response"
  type "rails", /\ARails::Application::Configuration/, "action_mailer", "::ActiveSupport::OrderedOptions"
  type "rails", /\ARails::Application::Configuration/, "session_options", "::Hash[::Symbol, untyped]"
  type "rails", /\ATime\z/, "days_in_month", "::Integer"

  # --- Other gems
  type "all", /\ATurbo::/, "turbo_stream_action_tag turbo_frame_tag turbo_stream_from turbo_include_tags", "::ActiveSupport::SafeBuffer"
  type "all", /\ATurbo::/, "broadcast_render_later_to broadcast_prepend_to broadcast_remove_to broadcast_append_to broadcast_replace_to broadcast_update_to broadcast_action_to broadcast_refresh_to", "nil"
  type "all", /\ATurbo::/, "verified_stream_name_from_params verified_stream_name", "::String?"
  type "all", /\ATurbo::/, "signed_stream_name", "::String"
  type "all", /\ARedcarpet::Markdown/, "render", "::String"
  type "all", /\ARedcarpet::Markdown\z/, "new", "::Redcarpet::Markdown"
  type "all", /\AFrontMatterParser::Parser/, "parse_file", "::FrontMatterParser::Parsed"
  klass "all", "FrontMatterParser::Parsed", { "content" => "::String", "front_matter" => "::Hash[::String, untyped]", "[]" => "untyped" }
  type "all", /\AI18n/, "t translate l localize", "::String"
  type "all", /\ARack::Headers/, "[]= delete", "::String?"
  type "all", /\AYARD::CodeObjects/, "docstring", "::YARD::Docstring"
  type "all", /\AYARD::CodeObjects/, "path file source signature", "::String"
  type "all", /\AYARD::CodeObjects/, "name", "::Symbol"
  type "all", /\AYARD::CodeObjects/, "line", "::Integer"
  type "all", /\AYARD::CodeObjects/, "is_alias?", "bool"
  type "all", /\AYARD::/, "clear delete_from_disk run enter_level generate= save_yardoc= excluded= use_yardopts_file=", "nil"
  type "all", /\AYARD::Config/, "options", "::Hash[::Symbol, untyped]"
  klass "all", "YARD::Docstring", {}, above: "::String"
  type "all", /\AWillPaginate/, "page paginate per_page", "self"
  type "all", /\AWillPaginate/, "total_pages current_page total_entries", "::Integer"
  type "all", /\AExcon::Response/, "body", "::String"
  type "all", /\AExcon::Response/, "status", "::Integer"
  type "all", /\AExcon::Response/, "headers", "::Hash[::String, ::String]"
  type "all", /\AGitHubBub::Response/, "success? last_page? first_page?", "bool"
  type "all", /\ABundler::LockfileParser/, "specs", "::Array[::Bundler::LazySpecification]"
  type "all", /\ABundler::Fetcher/, "fetch_spec", "::Gem::Specification?"
  klass "all", "Bundler::LazySpecification", { "name" => "::String", "version" => "::Gem::Version", "source" => "::Bundler::Source" }
  type "all", /\AWicked::/, "render_wizard redirect_to_next", "::String"
  type "all", /\AWicked::/, "steps", "nil"
  type "all", /\AValidateEmail/, "valid? mx_valid?", "bool"
  type "all", /\ADevise/, "friendly_token", "::String"
  type "all", /\ADevise/, "stored_location_for after_sign_in_path_for", "::String?"
  type "all", /\ADevise/, "sign_in_and_redirect sign_in sign_out devise", "nil"
  type "all", /\APrawn::Document/, "width_of", "::Float"
  type "all", /\APrawn::Document/, "font font_size=", "nil"
  type "all", /\A(?:ScoutApm|Sentry)/, "add add_user set_user capture_event capture_message capture_exception add_breadcrumb set_tags set_extras", "nil"
  type "all", /\ARack::Session/, "[]=", "nil"

  type "all", /\APlatformAgent/, "user_agent", "::UserAgent"
  type "all", /\APlatformAgent/, "os", "::String?"
  type "all", /\AI18n/, "locale default_locale", "::Symbol"
  type "all", /\AI18n/, "available_locales", "::Array[::Symbol]"
  type "all", /\ANokogiri::HTML5/, "fragment", "::Nokogiri::HTML5::DocumentFragment"
  type "all", /\ANokogiri/, "HTML parse HTML5", "::Nokogiri::HTML4::Document"
  type "all", /\ANokogiri::XML/, "css xpath search children", "::Nokogiri::XML::NodeSet"
  type "all", /\ANokogiri::XML/, "at at_css at_xpath", "::Nokogiri::XML::Element?"
  type "all", /\ANokogiri::XML/, "text content inner_html to_html to_s name inner_text", "::String"
  type "all", /\ANokogiri::XML/, "[]", "::String?"
  type "all", /\ARack::Headers/, "[]", "::String?"
  type "all", /\AGearedPagination::Controller/, "set_page_and_extract_portion_from", "::ActiveRecord::Relation"
  type "all", /\ASQLite3::Database/, "close", "nil"
  type "all", /\ASQLite3::Database/, "get_first_value", "(::Integer | ::String | ::Float | nil)"
  type "all", /\ABCrypt::Password/, "is_password?", "bool"
  type "all", /\AResque/, "after_prefork term_behavior= work graceful_term= run", "nil"
  type "all", /\AZip::Entry/, "size", "::Integer"
  type "all", /\AZip::Entry/, "get_input_stream", "::Zip::InputStream"
  type "all", /\ATurbo::Broadcastable/, "broadcast_refresh broadcasts_refreshes broadcast_refresh_later", "nil"
  type "all", /\AConcurrent::Synchronization::SafeInitialization/, "new", "instance"

  type "all", /\AMail::Message/, "content_type", "::String?"
  type "all", /\AMail::Message/, "to", "::Array[::String]?"
  type "all", /\AMail::Message/, "parts", "::Mail::PartsList"
  type "all", /\ACommonmarker/, "new parse", "::Commonmarker::Node"
  type "all", /\AROTP::TOTP/, "interval", "::Integer"
  type "all", /\ASQLite3::Database/, "execute", "::Array[untyped]"
  type "all", /\ASVG::Graph/, "burn_svg_only", "::String"

  # --- Values from outside, each as the union of what it can be
  GIVEN = "(::String | ::Array[untyped] | ::ActionController::Parameters | ::ActionDispatch::Http::UploadedFile | nil)"
  type "outside", /\AActionController::Parameters\z|\ASigfactory::RouteParameters/, "[] fetch dig delete require expect", GIVEN
  type "outside", /\A(?:ActionDispatch::Request::Session|Rack::Session)/, "[] fetch dig delete", "(::String | ::Integer | ::Hash[untyped, untyped] | nil)"
  type "outside", /\AActiveSupport::Message/, "verify verified decrypt_and_verify", "(::String | ::Integer | ::Hash[untyped, untyped] | ::Array[untyped] | nil)"
  type "outside", /\AGitHubBub::Response/, "json_body", "(::Hash[::String, untyped] | ::Array[untyped])"
  type "outside", /\AActiveSupport::JSON|\AJSON|\APsych|\AYAML/, "decode parse load load_file safe_load", "(::Hash[::String, untyped] | ::Array[untyped] | ::String | ::Integer | ::Float | bool | nil)"
end
