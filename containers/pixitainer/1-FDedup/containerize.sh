#!/bin/bash

git clone https://gitlab.etu.umontpellier.fr/rapha-l-ribes-m2-internship/fdedup.git
cd fdedup
pixi run cargo build --release
pixi run containerize

cd ..
mv ./fdedup/fdedup.sif ../../fdedup.sif
rm -rf fdedup