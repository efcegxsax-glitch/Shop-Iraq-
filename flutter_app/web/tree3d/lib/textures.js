import * as THREE from 'three';






const textureLoader = new THREE.TextureLoader();

/**
 * Gets a bark texture for the specified bark type
 * @param {string} barkType 
 * @param {'ao' | 'color' | 'normal' | 'roughness'} fileType 
 * @param {THREE.Vector2} scale 
 * @returns 
 */
export function getBarkTexture(barkType, fileType, scale = { x: 1, y: 1 }) {
  const texture = textures.bark[barkType][fileType];
  texture.wrapS = THREE.RepeatWrapping;
  texture.wrapT = THREE.RepeatWrapping;
  texture.repeat.x = scale.x;
  texture.repeat.y = 1 / scale.y;
  return texture;
}

/**
 * Gets the leaf texture for the specified leaf type
 * @param {string} leafType 
 * @returns 
 */
export function getLeafTexture(leafType) {
  return textures.leaves[leafType];
}

/**
 * 
 * @param {string} url Path to texture
 * @param {THREE.Vector2} scale Scale of the texture repeat
 * @param {boolean} srgb Set to true to set texture color space to SRGB
 * @returns {THREE.Texture}
 */
const loadTexture = (url, srgb = true) => {
  const texture = textureLoader.load(url);
  texture.premultiplyAlpha = true;
  if (srgb) {
    texture.colorSpace = THREE.SRGBColorSpace;
  }

  return texture;
};

const base = new URL('../assets/', import.meta.url);
const cache = {};
const lazy = (file, srgb) => cache[file] || (cache[file] = loadTexture(new URL(file, base).href, srgb));
const bark = (k) => ({
  get ao() { return lazy('bark/' + k + '_ao_1k.jpg', false); },
  get color() { return lazy('bark/' + k + '_color_1k.jpg', true); },
  get normal() { return lazy('bark/' + k + '_normal_1k.jpg', false); },
  get roughness() { return lazy('bark/' + k + '_roughness_1k.jpg', false); },
});
const textures = {
  bark: { birch: bark('birch'), oak: bark('oak'), pine: bark('pine'), willow: bark('willow') },
  leaves: {
    get ash() { return lazy('leaves/ash_color.png', true); },
    get aspen() { return lazy('leaves/aspen_color.png', true); },
    get oak() { return lazy('leaves/oak_color.png', true); },
    get pine() { return lazy('leaves/pine_color.png', true); },
  },
};