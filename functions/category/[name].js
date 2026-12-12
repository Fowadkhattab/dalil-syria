import { renderDirectoryLanding } from '../_lib/directory-page.js';

export async function onRequestGet({ params }) {
  return renderDirectoryLanding('category', params.name || '');
}
