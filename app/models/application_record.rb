class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  # Soft delete by default for every model and future model.
  acts_as_paranoid
end
