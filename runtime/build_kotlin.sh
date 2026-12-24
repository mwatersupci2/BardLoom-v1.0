#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
cache="$HOME/.gradle/caches/modules-2/files-2.1"
jar(){ find "$cache/$1/$2/$3" -name "$2-$3.jar" -print -quit; }
compiler=$(jar org.jetbrains.kotlin kotlin-compiler-embeddable 2.0.21)
stdlib=$(jar org.jetbrains.kotlin kotlin-stdlib 2.0.21)
script=$(jar org.jetbrains.kotlin kotlin-script-runtime 2.0.21)
reflect=$(jar org.jetbrains.kotlin kotlin-reflect 1.6.10)
trove=$(jar org.jetbrains.intellij.deps trove4j 1.0.20200330)
coroutine=$(jar org.jetbrains.kotlinx kotlinx-coroutines-core-jvm 1.6.4)
annotation=$(jar org.jetbrains annotations 13.0)
gson=$(jar com.google.code.gson gson 2.10.1)
java -XX:ActiveProcessorCount=1 -Xmx768m -cp "$compiler:$stdlib:$script:$reflect:$trove:$coroutine:$annotation" org.jetbrains.kotlin.cli.jvm.K2JVMCompiler -no-stdlib -no-reflect -jvm-target 17 -cp "$stdlib:$gson:$annotation" -d bard-hybrid20-kotlin.jar kotlin/*.kt
java -XX:ActiveProcessorCount=1 -Dbard.native.lib="$PWD/libbardhybrid-host.so" -cp "bard-hybrid20-kotlin.jar:$stdlib:$gson" com.everweave.app.bard.SmokeKt
if [[ -n "${BARD_SNAPSHOT:-}" ]]; then
 java -XX:ActiveProcessorCount=1 -Xmx512m -Dbard.native.lib="$PWD/libbardhybrid-host.so" -cp "bard-hybrid20-kotlin.jar:$stdlib:$gson" com.everweave.app.bard.SnapshotSmokeKt "$BARD_SNAPSHOT"
fi
if [[ -n "${BARD_SCENE_TEST:-}" ]]; then
 java -XX:ActiveProcessorCount=1 -Xmx512m -Dbard.native.lib="$PWD/libbardhybrid-host.so" -cp "bard-hybrid20-kotlin.jar:$stdlib:$gson" com.everweave.app.bard.SceneSmokeKt "$BARD_SCENE_TEST"
fi
