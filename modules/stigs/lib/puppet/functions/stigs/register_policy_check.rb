# frozen_string_literal: true

Puppet::Functions.create_function(:'stigs::register_policy_check', Puppet::Functions::InternalFunction) do
  dispatch :register do
    scope_param
    param 'Type', :feature_type
    param 'Hash[String[1], Array[String[1], 1]]', :unit_packages
    param 'Hash[String[1], String[1]]', :socket_targets
  end

  def register(scope, feature_type, unit_packages, socket_targets)
    check = method(:validate_catalog)
    validator = Class.new(Puppet::Parser::Compiler::CatalogValidator) do
      define_method(:validate) { check.call(catalog, feature_type, unit_packages, socket_targets) }
    end
    scope.compiler.add_catalog_validator(validator)
  end

  def validate_catalog(catalog, feature_type, unit_packages, socket_targets)
    resources = catalog.resources.reject(&:virtual?)
    packages = resources.select { |resource| resource.type == 'Package' }
    services = resources.select { |resource| resource.type == 'Service' }
    packages_by_name = packages.group_by { |package| package[:name] || package.title }
    active_units = services.select { |service| active_unit?(service) }
    features = packages.to_h do |package|
      state = %w[absent purged].include?(package[:ensure].to_s) ? 'absent' : 'available'
      [package.ref, { 'state' => state, 'required_by' => [] }]
    end

    services.each do |service|
      if service[:enable].to_s == 'mask'
        features[unit_ref(unit_name(service))] = { 'state' => 'masked', 'required_by' => [] }
      elsif %w[stopped false].include?(service[:ensure].to_s)
        features[unit_ref(unit_name(service))] ||= { 'state' => 'stopped', 'required_by' => [] }
      end
    end
    resources.each do |resource|
      if resource.type == 'Exec' && resource.tags.include?('stigs_service_mask')
        features[unit_ref(resource.title.delete_prefix('mask '))] = { 'state' => 'masked', 'required_by' => [] }
      end

      # A stopped service or removed file can be managed without its package.
      needs_packages = resource.type == 'Exec' ||
                       (resource.type == 'File' && resource[:ensure].to_s != 'absent') ||
                       (resource.type == 'Service' && active_unit?(resource))
      next unless needs_packages

      [resource[:require]].flatten.compact.each do |requirement|
        next if requirement == :undef

        dependency = catalog.resource(requirement.to_s)
        next unless dependency&.type == 'Package' && !dependency.virtual?

        features.fetch(dependency.ref).fetch('required_by') << resource.ref
      end
    end

    active_units.each do |service|
      unit = unit_name(service)
      unit_feature = features[unit_ref(unit)]
      if unit_feature && (unit_feature['state'] == 'masked' || running_unit?(service))
        unit_feature['required_by'] << "#{service.ref} (activation requested)"
      end

      unit_packages.fetch(unit, []).each do |name|
        packages_by_name.fetch(name, []).each do |package|
          features.fetch(package.ref).fetch('required_by') << service.ref
        end
      end

      target_unit = socket_targets[unit]
      if target_unit && (target = features[unit_ref(target_unit)])
        target['required_by'] << "#{service.ref} (socket activation)"
      end
    end

    return if feature_type.instance?(features)

    conflicts = features.sort.filter_map do |reference, feature|
      state = feature.fetch('state')
      consumers = feature.fetch('required_by')
      next if state == 'available' || consumers.empty?

      "#{reference} is set to #{state}, but is required by #{consumers.uniq.sort.join(', ')}"
    end
    raise Puppet::Parser::Compiler::CatalogValidationError,
          "Conflicting package and service policy:\n  #{conflicts.join("\n  ")}"
  end

  def active_unit?(resource)
    running_unit?(resource) || %w[true delayed].include?(resource[:enable].to_s)
  end

  def running_unit?(resource)
    %w[running true].include?(resource[:ensure].to_s)
  end

  def unit_name(resource)
    name = resource[:name] || resource.title
    name.match?(/\.(automount|device|mount|path|scope|service|slice|socket|swap|target|timer)\z/) ? name : "#{name}.service"
  end

  def unit_ref(name)
    "Service[#{name}]"
  end
end
