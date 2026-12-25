const FLAVOURS = `    flavorDimensions += "environment"
    productFlavors {
        create("staging") {
            dimension = "environment"
            applicationIdSuffix = ".staging"
            manifestPlaceholders["appLabel"] = "GFF Staging"
        }
        create("production") {
            dimension = "environment"
            manifestPlaceholders["appLabel"] = "Global Fantasy Football"
        }
    }

`;

export function addFlavours(gradle) {
  if (gradle.includes('productFlavors')) return gradle;
  if (!/^ {4}buildTypes \{/m.test(gradle))
    throw new Error('build.gradle.kts has an unknown layout');
  return gradle.replace(/^ {4}buildTypes \{/m, `${FLAVOURS}    buildTypes {`);
}

export function addLabelPlaceholder(manifest) {
  if (manifest.includes('${appLabel}')) return manifest;
  if (!/android:label="[^"]*"/.test(manifest)) throw new Error('AndroidManifest.xml has no label');
  // A function avoids "$" being read as a replacement pattern.
  return manifest.replace(/android:label="[^"]*"/, () => 'android:label="${appLabel}"');
}
