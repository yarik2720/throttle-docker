<?php

$base = include __DIR__ . '/config.base.php';

$env = function ($name, $default = null) {
    $value = getenv($name);
    return ($value === false || $value === '') ? $default : $value;
};

$bool = function ($name, $default = false) use ($env) {
    $value = strtolower((string)$env($name, $default ? '1' : '0'));
    return in_array($value, array('1', 'true', 'yes', 'on'), true);
};

$csv = function ($name, array $default = array()) use ($env) {
    $value = $env($name, null);
    if ($value === null) {
        return $default;
    }

    $items = array_filter(array_map('trim', explode(',', $value)), 'strlen');
    return array_values($items);
};

return array_merge($base, array(
    'debug' => $bool('THROTTLE_DEBUG', false),
    'maintenance' => $bool('THROTTLE_MAINTENANCE', false),

    'db.host' => $env('THROTTLE_DB_HOST', 'mysql'),
    'db.user' => $env('THROTTLE_DB_USER', 'throttle'),
    'db.password' => $env('THROTTLE_DB_PASSWORD', ''),
    'db.name' => $env('THROTTLE_DB_NAME', 'throttle'),

    'redis.host' => $env('THROTTLE_REDIS_HOST', 'redis'),
    'redis.port' => (int)$env('THROTTLE_REDIS_PORT', 6379),

    'hostname' => $env('THROTTLE_HOSTNAME', 'localhost'),
    'trusted-proxies' => $csv('THROTTLE_TRUSTED_PROXIES', array()),

    'admins' => $csv('THROTTLE_ADMINS', array()),
    'developers' => $csv('THROTTLE_DEVELOPERS', array()),

    'apikey' => $env('THROTTLE_STEAM_API_KEY', false),
    'accelerator' => $env('THROTTLE_ACCELERATOR_VERSION', false),

    'symbol-stores' => $csv('THROTTLE_SYMBOL_STORES', array('public', 'microsoft', 'mozilla')),
));
