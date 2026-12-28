# frozen_string_literal: true

logger = Rails.logger
logger.extend(Module.new)
logger.info(Order.count)
