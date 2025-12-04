import { useState } from 'react';
import { useDropzone } from 'react-dropzone';
import { router } from '@inertiajs/react';

export default function Home({ result, success, message }) {
  const [uploading, setUploading] = useState(false);
  const [error, setError] = useState(null);

  const onDrop = async (acceptedFiles) => {
    if (acceptedFiles.length === 0) return;

    const file = acceptedFiles[0];
    setUploading(true);
    setError(null);

    const formData = new FormData();
    formData.append('image', file);

    router.post('/upload', formData, {
      preserveState: false,
      onError: (errors) => {
        setError('Upload failed. Please check the file and try again.');
        setUploading(false);
      },
      onFinish: () => {
        setUploading(false);
      }
    });
  };

  const { getRootProps, getInputProps, isDragActive } = useDropzone({
    onDrop,
    accept: {
      'image/jpeg': ['.jpg', '.jpeg'],
      'image/png': ['.png'],
      'image/webp': ['.webp']
    },
    maxFiles: 1,
    disabled: uploading
  });

  return (
    <div className="min-h-screen bg-black text-green-400 font-mono p-8">
      <div className="max-w-4xl mx-auto">
        <h1 className="text-4xl mb-8 text-center">TRACK ID HUNTER /// SYSTEM ONLINE</h1>

        {/* Upload Zone */}
        <div
          {...getRootProps()}
          className={`border-2 border-dashed rounded-lg p-12 text-center cursor-pointer transition-colors mb-8
            ${isDragActive ? 'border-green-500 bg-green-900/20' : 'border-green-700 hover:border-green-500'}
            ${uploading ? 'opacity-50 cursor-not-allowed' : ''}`}
        >
          <input {...getInputProps()} />
          {uploading ? (
            <p className="text-xl">/// ANALYZING TRACKLIST...</p>
          ) : isDragActive ? (
            <p className="text-xl">/// DROP IMAGE HERE</p>
          ) : (
            <div>
              <p className="text-xl mb-2">/// DROP TRACKLIST IMAGE HERE</p>
              <p className="text-sm opacity-70">or click to select</p>
              <p className="text-xs opacity-50 mt-4">Supported: JPEG, PNG, WebP (max 10MB)</p>
            </div>
          )}
        </div>

        {/* Error Message */}
        {error && (
          <div className="bg-red-900/30 border border-red-700 rounded p-4 mb-8">
            <p className="text-red-400">/// ERROR: {error}</p>
          </div>
        )}

        {/* Success Message */}
        {success && message && (
          <div className="bg-green-900/30 border border-green-700 rounded p-4 mb-8">
            <p>/// {message}</p>
          </div>
        )}

        {/* Results */}
        {result && result.tracks && result.tracks.length > 0 && (
          <div className="border border-green-700 rounded-lg p-6">
            <h2 className="text-2xl mb-4">/// IDENTIFIED TRACKS: {result.total_tracks}</h2>
            <div className="space-y-4">
              {result.tracks.map((track, index) => (
                <div key={index} className="border-l-2 border-green-700 pl-4 py-2">
                  <div className="text-lg">{track.artist} - {track.title}</div>
                  {track.label && (
                    <div className="text-sm opacity-70">Label: {track.label}</div>
                  )}
                  {track.year && (
                    <div className="text-sm opacity-70">Year: {track.year}</div>
                  )}
                  {track.catalog_number && (
                    <div className="text-sm opacity-70">Catalog: {track.catalog_number}</div>
                  )}
                </div>
              ))}
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
