#!/bin/bash

pixi containerize -o ../../fastp.sif -a .pixi/envs/default/bin:/usr/local/ -a .pixi/envs/default/lib:/usr/local/ --no-install