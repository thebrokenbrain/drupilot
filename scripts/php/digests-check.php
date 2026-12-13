<?php

/**
 * @file
 * drupilot — scripts/php/digests-check.php
 *
 * Says which rules of the drupal-digests layer the Rector installed in the
 * Drupal root cannot build: the upstream rules are AI-generated and follow
 * its `main` branch, so one can name a class this Rector no longer ships
 * (UseNodesToAddCollector, gone from Rector 2.9), and Rector builds every
 * registered rule before it runs any, so that one rule stops the whole pass.
 *
 * Reads "FILE<TAB>CLASS" lines on STDIN (FILE relative to the working
 * directory), loads each file and checks that its rule class exists and that
 * every class its constructor asks for does. Prints "FILE<TAB>MISSING" for
 * each rule that cannot be built. No rule is constructed or run.
 *
 * Staged into the Drupal root by stage_runtime (scripts/lib/cache.sh) and run
 * there by scripts/analysis/run-rector.sh:
 *
 *   $(drupal_runner) php .drupilot/runtime/digests-check.php
 *
 * Exit codes: 0 ok, 2 no Rector in vendor/autoload.php. A fatal error PHP
 * cannot catch ends it early: the caller keeps the lines already printed.
 */

declare(strict_types=1);

ini_set('display_errors', 'stderr');
$autoload = getcwd() . '/vendor/autoload.php';
if (!is_file($autoload)) {
  fwrite(STDERR, "digests-check: no vendor/autoload.php in " . getcwd() . "\n");
  exit(2);
}
require $autoload;
if (!class_exists('Rector\\Config\\RectorConfig')) {
  fwrite(STDERR, "digests-check: rector/rector is not installed\n");
  exit(2);
}

/**
 * The first class a rule needs and this Rector does not have, or NULL.
 */
function drupilot_missing_class(string $file, string $class): ?string {
  ob_start();
  try {
    require_once $file;
    $constructor = (new ReflectionClass($class))->getConstructor();
  }
  catch (Throwable $e) {
    return preg_match('/"([^"]+)" (?:not found|does not exist)/', $e->getMessage(), $m) ? $m[1] : 'error';
  }
  finally {
    ob_end_clean();
  }
  foreach ($constructor ? $constructor->getParameters() : [] as $parameter) {
    $type = $parameter->getType();
    if ($type instanceof ReflectionNamedType && !$type->isBuiltin() && !$parameter->isOptional()) {
      $name = $type->getName();
      if (!class_exists($name) && !interface_exists($name)) {
        return $name;
      }
    }
  }
  return NULL;
}

while (($line = fgets(STDIN)) !== FALSE) {
  [$file, $class] = explode("\t", rtrim($line, "\r\n")) + [1 => ''];
  if ($file === '' || $class === '') {
    continue;
  }
  $missing = drupilot_missing_class(getcwd() . '/' . $file, $class);
  if ($missing !== NULL) {
    echo $file, "\t", $missing, "\n";
  }
}
